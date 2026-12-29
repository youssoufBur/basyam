import 'package:flutter/material.dart';

import '../navigateur.dart';
import '../securite/domaines.dart';
import '../securite/garde.dart';
import 'commun.dart';
import 'theme.dart';

/// Page affichée à la place d'un site arrêté. Dessinée par l'application :
/// un site ne peut ni l'imiter dans la barre, ni la fermer.
class PageAlerte extends StatefulWidget {
  const PageAlerte({super.key, required this.onglet});
  final Onglet onglet;
  @override
  State<PageAlerte> createState() => _PageAlerteState();
}

class _PageAlerteState extends State<PageAlerte> {
  bool _details = false;

  @override
  Widget build(BuildContext context) {
    final o = widget.onglet, d = o.alerte;
    if (d == null) return const SizedBox.shrink();
    final nav = PorteeNav.de(context), c = Teintes.de(context), a = d.analyse;
    final service = nav.garde.service(a.officiel);
    final hote = enUnicode(a.hote);
    final (icone, couleur, titre, texte) = switch (d.action) {
      Mesure.bloquer => (
          Icons.block_rounded, c.danger, t('Site bloqué', 'Site blocked'),
          t('« $hote » figure sur la liste noire nationale des sites frauduleux.', '“$hote” is on the national list of fraudulent sites.')
        ),
      Mesure.nonValide => (
          Icons.rule_rounded, c.etat, t('Site non validé', 'Site not approved'),
          t('Le mode « sites validés » est actif. « $hote » n’est pas encore dans votre liste.',
              '“Approved sites only” is on. “$hote” is not on your list yet.')
        ),
      _ => (
          Icons.gpp_maybe_rounded, c.danger,
          service != null ? t('Ce site imite ${service.domaine}', 'This site imitates ${service.domaine}') : t('Ce site semble trompeur', 'This site looks deceptive'),
          t('Vous alliez ouvrir « $hote ». N’y saisissez ni mot de passe, ni code Mobile Money.',
              'You were about to open “$hote”. Do not enter a password or a Mobile Money code there.')
        ),
    };
    return ColoredBox(
      color: c.page,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: couleur.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
                child: Icon(icone, size: 40, color: couleur),
              ),
              const SizedBox(height: 20),
              Text(titre, style: TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w700, color: c.encre)),
              const SizedBox(height: 12),
              Text(texte, style: TextStyle(fontSize: 16, height: 1.5, color: c.discret)),
              const SizedBox(height: 24),
              if (service != null && d.action != Mesure.nonValide) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('site-officiel'),
                    onPressed: () => nav.ouvrir(o, 'https://${service.domaine}'),
                    style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
                    icon: const Icon(Icons.verified_rounded),
                    label: Text(t('Aller sur ${service.domaine}', 'Go to ${service.domaine}')),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  key: const Key('quitter-alerte'),
                  onPressed: () => nav.quitterAlerte(o),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(16)),
                  child: Text(t('Revenir en arrière', 'Go back')),
                ),
              ),
              if (d.action == Mesure.nonValide) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => nav.validerSite(o),
                    child: Text(t('Valider ${domaineEnregistrable(a.hote)} et ouvrir', 'Approve ${domaineEnregistrable(a.hote)} and open')),
                  ),
                ),
              ],
              if (d.action == Mesure.avertir) ...[
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => setState(() => _details = !_details),
                  child: Text(_details ? t('Masquer les détails', 'Hide details') : t('Pourquoi cette alerte ?', 'Why this warning?')),
                ),
                if (_details) ...[
                  const SizedBox(height: 8),
                  Text(t('Risque estimé : ${a.score} sur 100', 'Estimated risk: ${a.score} out of 100'),
                      style: TextStyle(fontWeight: FontWeight.w600, color: c.encre)),
                  for (final r in a.raisons)
                    Padding(padding: const EdgeInsets.only(top: 8), child: Text('• $r', style: TextStyle(height: 1.4, color: c.discret))),
                  const SizedBox(height: 12),
                  TextButton(
                    key: const Key('continuer'),
                    style: TextButton.styleFrom(foregroundColor: c.danger),
                    onPressed: () => nav.continuerMalgreAlerte(o),
                    child: Text(t('Ouvrir quand même, je connais ce site', 'Open anyway, I know this site')),
                  ),
                ],
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class PageErreur extends StatelessWidget {
  const PageErreur({super.key, required this.onglet});
  final Onglet onglet;
  @override
  Widget build(BuildContext context) {
    final nav = PorteeNav.de(context), c = Teintes.de(context), e = onglet.erreurPage;
    if (e == null) return const SizedBox.shrink();
    final hote = hoteDe(e.url);
    final (icone, titre, texte) = e.certificat
        ? (Icons.no_encryption_rounded, t('Connexion refusée par sécurité', 'Connection refused for safety'),
            t('Le certificat de « $hote » n’est pas valide. Quelqu’un pourrait intercepter la connexion. Vérifiez aussi la date de votre appareil.',
                'The certificate of “$hote” is not valid. Someone may be intercepting the connection. Also check your device date.'))
        : e.http
            ? (Icons.lock_open_rounded, t('Ce site ne propose pas HTTPS', 'This site does not support HTTPS'),
                t('Sans HTTPS, ce que vous lisez ou saisissez sur « $hote » peut être vu et modifié en chemin.',
                    'Without HTTPS, what you read or type on “$hote” can be seen and changed in transit.'))
            : (Icons.cloud_off_rounded, t('Page inaccessible', 'Page unavailable'),
                t('« $hote » ne répond pas. Vérifiez l’adresse et votre connexion.', '“$hote” is not responding. Check the address and your connection.'));
    return ColoredBox(
      color: c.page,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icone, size: 48, color: e.certificat ? c.danger : c.discret),
              const SizedBox(height: 20),
              Text(titre, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: c.encre)),
              const SizedBox(height: 10),
              Text(texte, style: TextStyle(fontSize: 16, height: 1.5, color: c.discret)),
              if (e.description.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 10), child: Text(e.description, style: TextStyle(fontSize: 12, color: c.discret))),
              const SizedBox(height: 24),
              Wrap(spacing: 10, runSpacing: 10, children: [
                FilledButton.icon(
                    onPressed: () => nav.ouvrir(onglet, e.url), icon: const Icon(Icons.refresh_rounded), label: Text(t('Réessayer', 'Try again'))),
                if (e.http)
                  OutlinedButton(
                      key: const Key('ouvrir-http'), onPressed: () => nav.ouvrirEnHttp(onglet), child: Text(t('Ouvrir sans protection', 'Open without protection'))),
                TextButton(onPressed: () => nav.accueil(onglet), child: Text(t('Accueil', 'Home'))),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
