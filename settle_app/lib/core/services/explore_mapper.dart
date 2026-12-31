import 'package:flutter/material.dart';
import '../data/explore_figma_data.dart';

List<String> _stringList(dynamic value) {
  if (value is List) {
    return value.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
  }
  return const [];
}

String _sourceTitle(Map item) {
  final source = item['source'];
  if (source is Map) {
    final publisher = (source['publisher'] ?? '').toString();
    final title = (source['title'] ?? '').toString();
    if (publisher.isNotEmpty) return 'Official source · $publisher';
    if (title.isNotEmpty) return 'Official source · $title';
  }
  return 'Official source';
}

String _sourceSubtitle(Map item) {
  final source = item['source'];
  if (source is Map) {
    final parts = <String>[];
    if ((source['title'] ?? '').toString().isNotEmpty) {
      parts.add(source['title'].toString());
    }
    if ((source['last_verified'] ?? '').toString().isNotEmpty) {
      parts.add('Verified ${source['last_verified']}');
    }
    if (parts.isNotEmpty) return parts.join(' · ');
  }
  return '';
}

String _localIdFor(String type, Map item) {
  final key = (item['key'] ?? '').toString();
  final design = (item['design_screen'] ?? '').toString().toLowerCase();
  if (design.isNotEmpty) {
    for (final prefix in ['place', 'event', 'pass', 'offer']) {
      if (design.startsWith(prefix) && design.length > prefix.length) {
        final raw = design.substring(prefix.length);
        final mapped = _mapDesignName(prefix, raw);
        if (mapped != null) return mapped;
      }
    }
  }
  var id = key;
  for (final prefix in ['explore-', 'event-', 'pass-', 'offer-']) {
    if (id.startsWith(prefix)) {
      id = id.substring(prefix.length);
      break;
    }
  }
  if (type == 'event') {
    if (id == 'skate') return 'fun-skate';
    if (id == 'welcome') return 'welcome-coffee';
    if (id == 'winter-walk') return 'winter-walk';
  } else if (type == 'pass') {
    if (id == 'pama') return 'pama-pass';
  } else if (type == 'offer') {
    if (id == 'phone') return 'telecom';
  } else if (type == 'place') {
    if (id == 'rattray-marsh') return 'rattray-marsh';
    if (id == 'port-credit') return 'port-credit';
    if (id == 'riverwood') return 'riverwood';
  }
  return id;
}

String? _mapDesignName(String prefix, String raw) {
  final lower = raw.toLowerCase();
  if (prefix == 'place') {
    if (lower.contains('kariya')) return 'kariya';
    if (lower.contains('niagara')) return 'niagara';
    if (lower.contains('pama')) return 'pama';
    if (lower.contains('rattray')) return 'rattray-marsh';
    if (lower.contains('riverwood')) return 'riverwood';
    if (lower.contains('portcredit') || lower.contains('port-credit')) {
      return 'port-credit';
    }
  }
  if (prefix == 'event') {
    if (lower.contains('skate')) return 'fun-skate';
    if (lower.contains('welcome')) return 'welcome-coffee';
    if (lower.contains('winter')) return 'winter-walk';
    if (lower.contains('storytime')) return 'family-storytime';
  }
  if (prefix == 'pass') {
    if (lower.contains('ontarioparks')) return 'ontario-parks';
    if (lower.contains('conservation')) return 'conservation';
    if (lower.contains('pama')) return 'pama-pass';
    if (lower.contains('swim') || lower.contains('skate')) return 'swim-skate';
    if (lower.contains('rom')) return 'rom-pass';
  }
  if (prefix == 'offer') {
    if (lower.contains('bank')) return 'bank';
    if (lower.contains('furniture')) return 'furniture';
    if (lower.contains('phone') || lower.contains('telecom')) return 'telecom';
  }
  return null;
}

String _remoteIdFor(String type, Map item) => _localIdFor(type, item);

ExploreDetailPageData? buildRemoteDetail(
  Map<String, dynamic> remote,
  String localId,
) {
  final types = ['place', 'event', 'pass', 'offer'];
  for (final type in types) {
    final list = ((remote[type == 'pass' ? 'passes' : '${type}s'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e));
    for (final item in list) {
      if (_localIdFor(type, item) != localId) continue;
      final base = kExploreDetailPages[localId];
      final blocks = ((item['blocks'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final details = item['details'] is Map
          ? Map<String, dynamic>.from(item['details'] as Map)
          : <String, dynamic>{};

      final grid = <ExploreGridCell>[];
      details.forEach((k, v) {
        if (v is String && v.isNotEmpty && k != 'Why go' && k != 'Before you go') {
          grid.add(ExploreGridCell(k, v));
        }
      });
      if (type == 'event') {
        for (final entry in {
          if ((item['when_text'] ?? '').toString().isNotEmpty)
            'When': item['when_text'].toString(),
          if ((item['city'] ?? '').toString().isNotEmpty)
            'Where': item['city'].toString(),
          if ((item['cost'] ?? '').toString().isNotEmpty)
            'Cost': item['cost'].toString(),
        }.entries) {
          grid.add(ExploreGridCell(entry.key, entry.value));
        }
      }
      if (type == 'offer') {
        if ((item['code'] ?? '').toString().isNotEmpty) {
          grid.add(ExploreGridCell('Code', item['code'].toString()));
        }
        if ((item['ends_at'] ?? '').toString().isNotEmpty) {
          grid.add(ExploreGridCell('Ends', item['ends_at'].toString()));
        }
      }
      final bullets = <String>[];
      final secondBullets = <String>[];
      String? secondTitle;
      for (final b in blocks) {
        final btype = (b['type'] ?? '').toString();
        final data = b['data'] is Map
            ? Map<String, dynamic>.from(b['data'] as Map)
            : <String, dynamic>{};
        if (btype == 'steps') {
          bullets.addAll(_stringList(data['items']));
        } else if (btype == 'text') {
          final heading = (data['heading'] ?? '').toString();
          final list = _stringList(data['bullets']);
          if (heading.toLowerCase().contains('before')) {
            secondTitle = heading;
            secondBullets.addAll(list);
          } else {
            bullets.addAll(list);
          }
        } else if (btype == 'glance') {
          for (final row in ((data['rows'] as List?) ?? const []).whereType<Map>()) {
            final label = (row['label'] ?? '').toString();
            final value = (row['value'] ?? '').toString();
            if (label.isNotEmpty && value.isNotEmpty) {
              grid.add(ExploreGridCell(label, value));
            }
          }
        } else if (btype == 'warning') {
          final text = (data['text'] ?? '').toString();
          if (text.isNotEmpty) secondBullets.add(text);
        } else if (btype == 'free_help') {
          for (final entry in _stringList(data['items'])) {
            bullets.add(entry);
          }
        }
      }
      final whyGo = _stringList(details['Why go']);
      final beforeGo = _stringList(details['Before you go']);
      if (whyGo.isNotEmpty) {
        bullets
          ..clear()
          ..addAll(whyGo);
      }
      if (beforeGo.isNotEmpty) {
        secondTitle = 'Before you go';
        secondBullets
          ..clear()
          ..addAll(beforeGo);
      }
      final tags = _stringList(item['tags']);
      if (tags.isEmpty && base != null) tags.addAll(base.tags);
      final title = (item['name'] ?? item['title'] ?? base?.title ?? localId).toString();
      return ExploreDetailPageData(
        id: localId,
        eyebrow: type == 'place'
            ? 'PLACE · ${(item['category'] ?? 'Explore').toString().toUpperCase()}'
            : type == 'event'
                ? 'EVENT'
                : type == 'pass'
                    ? 'FREE PASS'
                    : 'OFFER · SPONSORED',
        title: title,
        tags: tags,
        bannerStart: base?.bannerStart ?? const Color(0xFF123332),
        bannerEnd: base?.bannerEnd ?? const Color(0xFF2E6B4F),
        bannerIcon: base?.bannerIcon ?? Icons.explore_rounded,
        grid: grid.isNotEmpty ? grid : (base?.grid ?? const []),
        sectionTitle: base?.sectionTitle ?? 'Why go',
        bullets: bullets.isNotEmpty ? bullets : (base?.bullets ?? const []),
        secondSectionTitle: secondTitle ?? base?.secondSectionTitle,
        secondBullets: secondBullets.isNotEmpty
            ? secondBullets
            : (base?.secondBullets ?? const []),
        numbered: base?.numbered ?? false,
        primaryLabel: type == 'place' ? 'Open in Maps' : (base?.primaryLabel ?? 'Learn more'),
        primaryRoute: base?.primaryRoute,
        secondaryLabel: base?.secondaryLabel ?? 'Save',
        sourceTitle: _sourceTitle(item),
        sourceSubtitle: _sourceSubtitle(item),
        promoCode: (item['code'] ?? '').toString().isNotEmpty
            ? item['code'].toString()
            : base?.promoCode,
        isSponsored: type == 'offer',
        showSecondarySave: base?.showSecondarySave ?? true,
      );
    }
  }
  return null;
}

ExploreListPageData? buildRemoteList(
  Map<String, dynamic> remote,
  String listId,
  ExploreListPageData fallback,
) {
  String? type;
  if (listId == 'places') type = 'place';
  if (listId == 'events') type = 'event';
  if (listId == 'free-passes') type = 'pass';
  if (listId == 'offers') type = 'offer';
  if (type == null) return null;
  final key = type == 'pass' ? 'passes' : '${type}s';
  final items = ((remote[key] as List?) ?? const [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
  if (items.isEmpty) return null;
  final groups = <ExploreListGroup>[];
  final entries = <ExploreCardEntry>[];
  for (int i = 0; i < items.length; i++) {
    final item = items[i];
    final id = _remoteIdFor(type, item);
    final title = (item['name'] ?? item['title'] ?? '').toString();
    if (title.isEmpty) continue;
    String subtitle;
    if (type == 'place') {
      final details = item['details'] is Map ? item['details'] as Map : const {};
      subtitle = [
        if ((details['Cost'] ?? '').toString().isNotEmpty) details['Cost'].toString(),
        if ((item['city'] ?? '').toString().isNotEmpty) item['city'].toString(),
      ].join(' · ');
    } else if (type == 'event') {
      subtitle = [
        if ((item['when_text'] ?? '').toString().isNotEmpty) item['when_text'].toString(),
        if ((item['city'] ?? '').toString().isNotEmpty) item['city'].toString(),
      ].join(' · ');
    } else if (type == 'offer') {
      subtitle = [
        if ((item['partner'] ?? '').toString().isNotEmpty) item['partner'].toString(),
        'Sponsored',
      ].join(' · ');
    } else {
      subtitle = (item['city'] ?? '').toString();
    }
    final details = item['details'] is Map ? item['details'] as Map : const {};
    final tags = _stringList(details['Good for']);
    entries.add(ExploreCardEntry(
      route: '/explore/$id',
      title: title,
      subtitle: subtitle,
      tags: tags.isNotEmpty ? tags : ['Free'],
      icon: type == 'event'
          ? Icons.event_rounded
          : type == 'offer'
              ? Icons.local_offer_rounded
              : type == 'pass'
                  ? Icons.confirmation_number_rounded
                  : Icons.park_rounded,
      iconBg: type == 'event'
          ? const Color(0xFF123332)
          : type == 'offer'
              ? const Color(0xFF6B538C)
              : const Color(0xFF2E6B4F),
    ));
  }
  if (entries.isEmpty) return null;
  groups.add(ExploreListGroup(items: entries));
  return ExploreListPageData(
    eyebrow: fallback.eyebrow,
    title: fallback.title,
    subtitle: fallback.subtitle,
    chips: fallback.chips,
    groups: groups,
    footerNote: fallback.footerNote,
  );
}
