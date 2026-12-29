/// Vérification de signatures Ed25519 (RFC 8032), en Dart pur.
///
/// Vérification uniquement : aucun secret n'est manipulé ici, donc pas de
/// risque de fuite par temps de calcul. Validée par les vecteurs du RFC.
library;

import 'dart:typed_data';
import 'package:crypto/crypto.dart' show sha512;

final _p = (BigInt.one << 255) - BigInt.from(19);
final _l = (BigInt.one << 252) + BigInt.parse('27742317777372353535851937790883648493');
final _d = (-BigInt.from(121665) * BigInt.from(121666).modInverse(_p)) % _p;
final _i = BigInt.two.modPow((_p - BigInt.one) >> 2, _p);
final _base = _decompresser(octetsDepuisHex('58${'66' * 31}'))!;

typedef _Point = (BigInt x, BigInt y, BigInt z, BigInt t);

final _Point _neutre = (BigInt.zero, BigInt.one, BigInt.one, BigInt.zero);

Uint8List octetsDepuisHex(String hex) => Uint8List.fromList(
    [for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16)]);

BigInt _entier(List<int> o) {
  var r = BigInt.zero;
  for (var i = o.length - 1; i >= 0; i--) {
    r = (r << 8) | BigInt.from(o[i]);
  }
  return r;
}

_Point _ajouter(_Point p, _Point q) {
  final a = ((p.$2 - p.$1) * (q.$2 - q.$1)) % _p;
  final b = ((p.$2 + p.$1) * (q.$2 + q.$1)) % _p;
  final c = (BigInt.two * p.$4 * q.$4 * _d) % _p;
  final d = (BigInt.two * p.$3 * q.$3) % _p;
  final e = b - a, f = d - c, g = d + c, h = b + a;
  return ((e * f) % _p, (g * h) % _p, (f * g) % _p, (e * h) % _p);
}

_Point _multiplier(BigInt s, _Point p) {
  var r = _neutre;
  for (var i = s.bitLength - 1; i >= 0; i--) {
    r = _ajouter(r, r);
    if ((s >> i).isOdd) r = _ajouter(r, p);
  }
  return r;
}

bool _egaux(_Point p, _Point q) =>
    (p.$1 * q.$3 - q.$1 * p.$3) % _p == BigInt.zero && (p.$2 * q.$3 - q.$2 * p.$3) % _p == BigInt.zero;

_Point? _decompresser(List<int> o) {
  if (o.length != 32) return null;
  final brut = _entier(o);
  final signe = brut >> 255;
  final y = brut & ((BigInt.one << 255) - BigInt.one);
  if (y >= _p) return null;
  final x2 = ((y * y - BigInt.one) * (_d * y * y + BigInt.one).modInverse(_p)) % _p;
  if (x2 == BigInt.zero) return signe == BigInt.one ? null : (BigInt.zero, y, BigInt.one, BigInt.zero);
  var x = x2.modPow((_p + BigInt.from(3)) >> 3, _p);
  if ((x * x - x2) % _p != BigInt.zero) x = (x * _i) % _p;
  if ((x * x - x2) % _p != BigInt.zero) return null;
  if ((x & BigInt.one) != signe) x = _p - x;
  return (x, y, BigInt.one, (x * y) % _p);
}

bool verifierEd25519(List<int> clePublique, List<int> message, List<int> signature) {
  if (clePublique.length != 32 || signature.length != 64) return false;
  final a = _decompresser(clePublique);
  final r = _decompresser(signature.sublist(0, 32));
  final s = _entier(signature.sublist(32));
  if (a == null || r == null || s >= _l) return false;
  // Refuse les clés de petit ordre, qui valideraient n'importe quoi.
  if (_egaux(_multiplier(BigInt.from(8), a), _neutre)) return false;
  final h = _entier(sha512.convert([...signature.sublist(0, 32), ...clePublique, ...message]).bytes) % _l;
  return _egaux(_multiplier(s, _base), _ajouter(r, _multiplier(h, a)));
}
