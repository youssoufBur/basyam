/// Registre livré avec l'application, utilisable sans réseau.
/// Il est remplacé dès qu'une liste signée plus récente est vérifiée.
library;

class ServiceOfficiel {
  const ServiceOfficiel(this.domaine, this.institution, {this.description = '', this.critique = false});
  final String domaine, institution, description;
  final bool critique;

  static ServiceOfficiel? depuisJson(Object? v) {
    if (v is! Map || v['domaine'] is! String) return null;
    return ServiceOfficiel(
      v['domaine'] as String,
      v['ministere'] is String ? v['ministere'] as String : '',
      description: v['description'] is String ? v['description'] as String : '',
      critique: v['est_critique'] == true,
    );
  }
}

const registreIntegre = [
  ServiceOfficiel('impots.gov.bf', 'Ministère de l’Économie, des Finances et de la Prospective',
      description: 'Impôts', critique: true),
  ServiceOfficiel('paiement.gov.bf', 'Ministère de l’Économie, des Finances et de la Prospective',
      description: 'Paiements publics', critique: true),
  ServiceOfficiel('etatcivil.gov.bf', 'Ministère de la Justice', description: 'État civil', critique: true),
  ServiceOfficiel('concours.gov.bf', 'Ministère de la Fonction Publique', description: 'Concours', critique: true),
  ServiceOfficiel('fonctionpublique.gov.bf', 'Ministère de la Fonction Publique', description: 'Fonction publique'),
  ServiceOfficiel('primature.gov.bf', 'Primature', description: 'Primature'),
  ServiceOfficiel('gov.bf', 'Primature', description: 'Portail du gouvernement', critique: true),
];

const listeNoireIntegree = {
  'impot.gov-bf.com',
  'concours-gov-bf.net',
  'etatcivii.gov.bf.services-en-ligne.com',
};

/// Clés publiques de confiance, inscrites dans l'application elle-même :
/// le serveur ne peut pas en imposer une autre.
const clesDeConfiance = {
  'cle-principale-2026': '5137ad29bd090becafef7a6f81a29901f7ae72d1f42eb5413208dc71935d401a',
};

/// Serveur des listes signées. À fournir à la compilation :
/// `flutter build apk --dart-define=BASYAM_SERVEUR=https://…`
const serveurListes = String.fromEnvironment('BASYAM_SERVEUR');
