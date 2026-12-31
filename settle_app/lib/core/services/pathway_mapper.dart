import '../../features/pathways/pathway_data.dart';

const Map<String, String> _routeKeyAliases = {
  '/pathway-psychologist': 'psychologist',
  '/pathway-psychotherapist': 'psychotherapist',
  '/pathway-optometrist': 'optometrist',
  '/pathway-optician': 'optician',
  '/pathway-chiropractor': 'chiropractor',
  '/pathway-massage': 'massage',
  '/pathway-kinesiologist': 'kinesiologist',
  '/pathway-audiologist-s-l-p': 'audiologist-slp',
  '/pathway-denturist': 'denturist',
  '/pathway-paralegal': 'paralegal',
  '/pathway-architect': 'architect',
  '/pathway-vet': 'vet',
  '/pathway-surveyor': 'surveyor',
  '/pathway-geoscientist': 'geoscientist',
  '/pathway-real-estate': 'real-estate',
  '/pathway-insurance': 'insurance',
  '/pathway-mortgage': 'mortgage',
  '/pathway-refrigeration': 'refrigeration',
  '/pathway-sheet-metal': 'sheet-metal',
  '/pathway-steamfitter': 'steamfitter',
  '/pathway-auto-tech': 'auto-tech',
  '/pathway-auto-body': 'auto-body',
  '/pathway-truck-coach': 'truck-coach',
  '/pathway-hairstylist': 'hairstylist',
  '/pathway-crane': 'crane',
  '/pathway-dental-hygienist': 'dental-hygienist',
  '/pathway-physio': 'physio',
  '/pathway-o-t': 'ot',
  '/pathway-m-l-t': 'mlt',
  '/pathway-m-r-t': 'mrt',
  '/pathway-r-t': 'rt',
};

String pathwayKeyForRoute(String routePath, String? title) {
  if (_routeKeyAliases.containsKey(routePath)) {
    return _routeKeyAliases[routePath]!;
  }
  if (routePath.startsWith('/pathway-remote/')) {
    return routePath.substring('/pathway-remote/'.length);
  }
  final slug = routePath.replaceFirst('/pathway-', '');
  if (title != null) {
    final norm = title.toLowerCase();
    for (final occ in regulatedOccupations) {
      if (occ.title.toLowerCase() == norm) {
        return _routeKeyAliases[occ.routePath] ?? occ.routePath.replaceFirst('/pathway-', '');
      }
    }
  }
  return slug;
}

List<RegulatedOccupation> mapRemotePathways(List<dynamic> remote) {
  final staticByTitle = {
    for (final occ in regulatedOccupations) occ.title.toLowerCase(): occ,
  };
  final out = <RegulatedOccupation>[];
  for (final entry in remote.whereType<Map>()) {
    final map = Map<String, dynamic>.from(entry);
    final key = (map['key'] ?? map['slug'] ?? '').toString();
    if (key.isEmpty) continue;
    final title = (map['profession'] ?? map['title'] ?? key).toString();
    final static = staticByTitle[title.toLowerCase()];
    final categoryRaw = (map['category'] ?? '').toString().toLowerCase();
    OccupationCategory category;
    if (categoryRaw.contains('health')) {
      category = OccupationCategory.healthcare;
    } else if (categoryRaw.contains('trade')) {
      category = OccupationCategory.trades;
    } else if (static != null) {
      category = static.category;
    } else if (key.contains('nurse') ||
        key.contains('physician') ||
        key.contains('pharmacist') ||
        key.contains('dentist') ||
        key.contains('midwife') ||
        key.contains('therapist') ||
        key.contains('psych') ||
        key.contains('opt') ||
        key.contains('dietitian') ||
        key.contains('hygien')) {
      category = OccupationCategory.healthcare;
    } else if (key.contains('electric') ||
        key.contains('plumb') ||
        key.contains('crane') ||
        key.contains('auto') ||
        key.contains('hairstylist') ||
        key.contains('steam') ||
        key.contains('sheet') ||
        key.contains('refrigeration')) {
      category = OccupationCategory.trades;
    } else {
      category = OccupationCategory.professions;
    }
    final regulator = (map['regulator'] ?? static?.regulator ?? '').toString();
    final routePath = static?.routePath ?? '/pathway-remote/$key';
    out.add(RegulatedOccupation(
      routePath: routePath,
      title: title,
      category: category,
      regulator: regulator.isNotEmpty ? regulator : 'Provincial regulator',
      timeline: static?.timeline ?? 'Varies by province',
      steps: static?.steps ??
          const [
            'Credential assessment & document verification',
            'Language proficiency requirement',
            'Licensing or trade examination',
            'Provincial registration & supervised practice (if required)',
          ],
    ));
  }
  return out;
}

RegulatedOccupation? remoteOccupationFor(
  List<dynamic> remote,
  String routePath, {
  String? remoteKey,
}) {
  final key = remoteKey ?? pathwayKeyForRoute(routePath, null);
  final mapped = mapRemotePathways(remote);
  for (final occ in mapped) {
    if (occ.routePath == routePath) return occ;
  }
  // Try matching by normalized key/title.
  final staticOcc = regulatedOccupationByPath[routePath];
  final title = staticOcc?.title.toLowerCase();
  for (final entry in remote.whereType<Map>()) {
    final map = Map<String, dynamic>.from(entry);
    final k = (map['key'] ?? '').toString();
    final t = (map['profession'] ?? map['title'] ?? '').toString().toLowerCase();
    if (k == key || (title != null && t == title)) {
      for (final occ in mapped) {
        if (occ.title.toLowerCase() == t &&
            (occ.regulator == (map['regulator'] ?? '').toString() ||
                occ.regulator.isNotEmpty)) {
          return occ;
        }
      }
    }
  }
  return mapped.isEmpty ? null : mapped.first;
}
