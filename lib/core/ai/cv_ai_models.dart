import 'dart:convert';

import '../domain/profile_models.dart';
import '../utils/contact_links.dart';
import '../utils/utils.dart';

class CvAiFailure implements Exception {
  const CvAiFailure(this.code);
  final String code;
}

class CvAiScope {
  const CvAiScope(this.section, {this.parentId});
  final String section;
  final String? parentId;
  Map<String, dynamic> toJson() => {
    'section': section,
    if (parentId != null) 'parentId': parentId,
  };

  bool permits(CvAiChange change) {
    if (section == 'all') return true;
    if (section == 'custom_entries') {
      return change.section == 'custom_entries' &&
              change.parentId == parentId ||
          change.section == 'custom_sections' &&
              change.id == parentId &&
              change.action == 'update';
    }
    return section == change.section;
  }
}

/// Limit the edit schema to the sections named in the request.
CvAiScope cvAiRequestScope(String request) {
  final sections = <String>{};
  const patterns = {
    'details': r'\b(summary|personal|professional title|email|phone)\b|ملخص|الاسم|البريد|الهاتف|العنوان المهني',
    'experiences':
        r'\b(experience|employment|work history)\b|خبرات|خبرتي|الخبرة',
    'education': r'\b(education|degree|school)\b|تعليم|الدراسة|الجامعة',
    'projects': r'\b(project|projects)\b|مشروع|مشاريع|المشروعات',
    'skills': r'\b(skill|skills)\b|مهارة|مهارات',
    'languages': r'\b(language|languages)\b|اللغات|لغة',
    'certificates':
        r'\b(certificate|certificates|certification)\b|شهادة|شهادات',
    'courses': r'\b(course|courses)\b|كورس|كورسات|دورة|الدورات',
  };
  for (final entry in patterns.entries) {
    if (RegExp(entry.value, caseSensitive: false).hasMatch(request)) {
      sections.add(entry.key);
    }
  }
  return CvAiScope(sections.length == 1 ? sections.single : 'all');
}

const cvAiFields = <String, Set<String>>{
  'details': {
    'fullName',
    'professionalTitle',
    'email',
    'phone',
    'location',
    'website',
    'links',
    'linkLabels',
    'summary',
    'militaryStatus',
    'additionalPhones',
  },
  'experiences': {
    'company',
    'position',
    'location',
    'employmentType',
    'dateRange',
    'descriptions',
    'descriptionItems',
    'links',
  },
  'education': {
    'institution',
    'qualification',
    'fieldOfStudy',
    'location',
    'dateRange',
    'grade',
    'description',
    'links',
  },
  'projects': {
    'title',
    'summary',
    'description',
    'descriptionItems',
    'dateRange',
    'technologies',
    'sourceUrl',
    'demoUrl',
    'websiteUrl',
  },
  'skills': {'name', 'category', 'proficiency'},
  'languages': {'name', 'proficiency'},
  'certificates': {
    'name',
    'issuer',
    'dateRange',
    'credentialId',
    'credentialUrl',
  },
  'courses': {'name', 'institution', 'dateRange', 'credentialUrl'},
  'awards': {'name', 'issuer', 'dateRange', 'description'},
  'volunteer': {
    'organization',
    'role',
    'location',
    'dateRange',
    'descriptions',
  },
  'publications': {'title', 'venue', 'dateRange', 'credentialUrl'},
  'references': {'name', 'relationship', 'email', 'phone', 'notes'},
  'custom_sections': {'title', 'category', 'entries'},
  'custom_entries': {
    'title',
    'content',
    'issuer',
    'dateRange',
    'credentialId',
    'url',
    'project',
  },
};

class CvAiChange {
  CvAiChange({
    required this.action,
    required this.section,
    required this.id,
    required this.data,
    this.parentId,
  }) : addedId = newId();
  final String action, section, id, addedId;
  final String? parentId;
  final Map<String, dynamic> data;

  factory CvAiChange.fromJson(Map<String, dynamic> json) {
    final action = json['action'];
    final section = json['section'];
    dynamic data = json['data'] ?? <String, dynamic>{};
    if (json.containsKey('dataJson')) {
      final encoded = json['dataJson'];
      if (json.containsKey('data') ||
          encoded is! String ||
          encoded.length > 32000) {
        throw const CvAiFailure('invalid_proposal');
      }
      try {
        data = jsonDecode(encoded);
      } catch (_) {
        throw const CvAiFailure('invalid_proposal');
      }
    }
    if (!{'add', 'update', 'remove'}.contains(action) ||
        !cvAiFields.containsKey(section) ||
        data is! Map ||
        json['id'] is! String ||
        json['parentId'] != null && json['parentId'] is! String) {
      throw const CvAiFailure('invalid_proposal');
    }
    final fields = Map<String, dynamic>.from(data);
    _checkFields(section as String, fields);
    if (action == 'remove' && fields.isNotEmpty ||
        action != 'remove' && fields.isEmpty ||
        section == 'details' && action != 'update' ||
        section == 'custom_sections' &&
            action == 'update' &&
            fields.containsKey('entries')) {
      throw const CvAiFailure('invalid_proposal');
    }
    return CvAiChange(
      action: action as String,
      section: section,
      id: json['id'] as String,
      parentId: json['parentId'] as String?,
      data: fields,
    );
  }
}

void _checkFields(String section, Map<String, dynamic> data) {
  void require(bool condition) {
    if (!condition) throw const CvAiFailure('invalid_proposal');
  }

  require(data.keys.every(cvAiFields[section]!.contains));
  for (final entry in data.entries) {
    final value = entry.value;
    if (value == null) continue;
    if (value is String) require(value.length <= 6000);
    if (value is List) require(value.length <= 100);
    switch (entry.key) {
      case 'links':
        require(
          value is List &&
              value.every((v) => v is String && contactWebUrl(v) != null),
        );
      case 'additionalPhones' || 'technologies' || 'descriptions':
        require(
          value is List && value.every((v) => v is String && v.length <= 6000),
        );
      case 'linkLabels':
        require(
          value is Map &&
              value.keys.every((v) => v is String) &&
              value.values.every((v) => v is String),
        );
      case 'proficiency':
        require(value is int && value >= 0 && value <= 5);
      case 'dateRange':
        require(value is Map);
        final dates = value as Map;
        require(dates.keys.every({'startIso', 'endIso', 'isCurrent'}.contains));
        require(dates['isCurrent'] == null || dates['isCurrent'] is bool);
        for (final key in ['startIso', 'endIso']) {
          if (dates[key] == null) continue;
          require(dates[key] is String);
          final date = dates[key] as String;
          final parsed = DateTime.tryParse(date);
          require(
            parsed != null &&
                RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) &&
                parsed.toIso8601String().substring(0, 10) == date,
          );
        }
      case 'descriptionItems':
        require(
          value is List &&
              value.every(
                (v) =>
                    v is Map &&
                    v.keys.every({'text', 'label'}.contains) &&
                    v['text'] is String &&
                    (v['label'] == null || v['label'] is String),
              ),
        );
      case 'entries':
        require(value is List && section == 'custom_sections');
        for (final item in value as List) {
          require(item is Map);
          _checkFields(
            'custom_entries',
            Map<String, dynamic>.from(item as Map),
          );
        }
      case 'project':
        require(value is Map);
        _checkFields('projects', Map<String, dynamic>.from(value as Map));
      default:
        require(value is String);
        if ({
          'url',
          'sourceUrl',
          'demoUrl',
          'websiteUrl',
          'credentialUrl',
          'website',
        }.contains(entry.key)) {
          require((value as String).isEmpty || contactWebUrl(value) != null);
        }
        if (section == 'custom_sections' && entry.key == 'category') {
          require(CustomSectionCategory.values.any((v) => v.name == value));
        }
    }
  }
}

class CvAiProposal {
  const CvAiProposal({required this.reply, required this.changes});
  final String reply;
  final List<CvAiChange> changes;
  factory CvAiProposal.fromJson(Map<String, dynamic> json) {
    if (json['reply'] is! String ||
        (json['reply'] as String).length > 6000 ||
        json['changes'] is! List ||
        (json['changes'] as List).length > 16) {
      throw const CvAiFailure('invalid_proposal');
    }
    return CvAiProposal(
      reply: json['reply'] as String,
      changes: [
        for (final change in json['changes'] as List)
          if (change is Map)
            CvAiChange.fromJson(Map<String, dynamic>.from(change))
          else
            throw const CvAiFailure('invalid_proposal'),
      ],
    );
  }

  UserProfile apply(UserProfile profile, CvAiScope scope) {
    final json =
        jsonDecode(jsonEncode(profile.toJson())) as Map<String, dynamic>;
    try {
      for (final change in changes) {
        if (!scope.permits(change)) throw const CvAiFailure('outside_scope');
        if (change.section == 'details') {
          (json['details'] as Map).addAll(change.data);
          continue;
        }
        final List<dynamic> list;
        if (change.section == 'custom_entries') {
          final parent = (json['custom_sections'] as List)
              .where((p) => p['id'] == change.parentId)
              .firstOrNull;
          if (parent == null) throw const CvAiFailure('invalid_proposal');
          list = parent['entries'] as List;
        } else {
          list = json[change.section] as List;
        }
        if (change.action == 'add') {
          final added = {...change.data, 'id': change.addedId};
          if (change.section == 'custom_sections') {
            added['entries'] = [
              for (final item in change.data['entries'] as List? ?? [])
                {...item as Map, 'id': newId()},
            ];
          }
          _validateEntry(change.section, added);
          _syncDescriptions(added, change.data);
          list.add(added);
        } else {
          final index = list.indexWhere((entry) => entry['id'] == change.id);
          if (index < 0) throw const CvAiFailure('invalid_proposal');
          if (change.action == 'remove') {
            list.removeAt(index);
          } else {
            final current = list[index] as Map<String, dynamic>;
            _mergeFields(current, change.data);
            _syncDescriptions(current, change.data);
            if (change.section == 'custom_entries' &&
                current['project'] is Map) {
              final project = current['project'] as Map;
              for (final key in ['title', 'dateRange']) {
                if (change.data.containsKey(key)) {
                  project[key] = change.data[key];
                }
              }
              if (change.data.containsKey('content')) {
                project['description'] = change.data['content'];
                project['descriptionItems'] = null;
              }
            }
            _validateEntry(change.section, current);
          }
        }
      }
      final result = UserProfile.fromJson(json);
      if (result.id != profile.id) throw const CvAiFailure('invalid_proposal');
      return result;
    } on CvAiFailure {
      rethrow;
    } catch (_) {
      throw const CvAiFailure('invalid_proposal');
    }
  }
}

void _mergeFields(Map<String, dynamic> target, Map<String, dynamic> fields) {
  for (final field in fields.entries) {
    if ((field.key == 'dateRange' || field.key == 'project') &&
        field.value is Map &&
        target[field.key] is Map) {
      _mergeFields(
        target[field.key] as Map<String, dynamic>,
        Map<String, dynamic>.from(field.value as Map),
      );
    } else {
      target[field.key] = field.value;
    }
  }
  _syncDescriptions(target, fields);
}

void _validateEntry(String section, Map<String, dynamic> entry) {
  final required = switch (section) {
    'experiences' => ['position', 'company'],
    'education' => ['qualification', 'institution'],
    'volunteer' => ['role', 'organization'],
    'projects' ||
    'publications' ||
    'custom_sections' ||
    'custom_entries' => ['title'],
    _ => ['name'],
  };
  if (!required.any((key) => (entry[key] as String? ?? '').trim().isNotEmpty)) {
    throw const CvAiFailure('invalid_proposal');
  }
  if (entry['project'] is Map) {
    final project = entry['project'] as Map<String, dynamic>;
    project['id'] ??= newId();
    _validateEntry('projects', project);
  }
  if (section == 'custom_sections') {
    for (final child in entry['entries'] as List? ?? []) {
      _validateEntry('custom_entries', Map<String, dynamic>.from(child as Map));
    }
  }
}

void _syncDescriptions(
  Map<String, dynamic> target,
  Map<String, dynamic> fields,
) {
  if (fields.containsKey('descriptionItems')) {
    final items = (fields['descriptionItems'] as List? ?? [])
        .map(
          (item) =>
              DescriptionItem.fromJson(Map<String, dynamic>.from(item as Map))
                  .formatted,
        )
        .toList();
    if (target.containsKey('descriptions')) target['descriptions'] = items;
    if (target.containsKey('description')) {
      target['description'] = items.join('\n');
    }
  } else if (fields.containsKey('descriptions') ||
      fields.containsKey('description')) {
    target['descriptionItems'] = null;
  }
}

/// CV text only: contact destinations, media and account metadata are not needed
/// to rewrite a summary or achievements and are omitted from the model context.
Map<String, dynamic> cvAiContext(UserProfile profile) {
  final json = jsonDecode(jsonEncode(profile.toJson())) as Map<String, dynamic>;
  json.remove('id');
  json.remove('updated_at');
  const omitted = {
    'email',
    'phone',
    'additionalPhones',
    'website',
    'links',
    'linkLabels',
    'avatarUrl',
    'media',
    'imageUrl',
    'credentialUrl',
    'sourceUrl',
    'demoUrl',
    'websiteUrl',
    'url',
  };
  void redact(dynamic value) {
    if (value is Map) {
      value.removeWhere((key, _) => omitted.contains(key));
      value.values.forEach(redact);
    } else if (value is List) {
      value.forEach(redact);
    }
  }

  redact(json);
  return json;
}
