import 'dart:io';
import 'package:xml/xml.dart';

/// Represents a single schema validation error detected by [MusicXmlXsdOfflineValidator].
class XsdValidationError {
  final String path;
  final String message;

  const XsdValidationError({required this.path, required this.message});

  @override
  String toString() => '[$path] $message';
}

/// Result of validating a MusicXML document against an offline XSD schema.
class XsdValidationResult {
  final List<XsdValidationError> errors;

  const XsdValidationResult({this.errors = const []});

  bool get isValid => errors.isEmpty;

  String formatSummary() {
    if (isValid) return 'Valid MusicXML 4.0 document (0 XSD errors).';
    return errors.map((e) => e.toString()).join('\n');
  }
}

/// Pure-Dart offline XML Schema (XSD) parser and validator for MusicXML 4.0.
///
/// Parses `test/fixtures/musicxml/musicxml_4_0.xsd` using `package:xml` without
/// any network access and validates documents against declared top-level
/// elements, complex types, groups, sequences, choices, occurrence bounds,
/// required attributes, simple type restrictions, and ID/IDREF integrity.
class MusicXmlXsdOfflineValidator {
  static const String defaultXsdRelativePath =
      'test/fixtures/musicxml/musicxml_4_0.xsd';

  final _XsdSchemaModel _schema;

  MusicXmlXsdOfflineValidator._(this._schema);

  /// Loads and parses an XSD schema file from disk without network access.
  factory MusicXmlXsdOfflineValidator.fromFile([
    String path = defaultXsdRelativePath,
  ]) {
    final resolved = _resolveLocalFile(path);
    final xsdContent = resolved.readAsStringSync();
    return MusicXmlXsdOfflineValidator.fromXsdString(xsdContent);
  }

  /// Parses an XSD schema directly from an XML string.
  factory MusicXmlXsdOfflineValidator.fromXsdString(String xsdContent) {
    final doc = XmlDocument.parse(xsdContent);
    final schema = _XsdSchemaParser().parse(doc);
    return MusicXmlXsdOfflineValidator._(schema);
  }

  static File _resolveLocalFile(String path) {
    final direct = File(path);
    if (direct.existsSync()) return direct;

    var dir = Directory.current;
    for (int i = 0; i < 6; i++) {
      final candidate = File('${dir.path}${Platform.pathSeparator}$path');
      if (candidate.existsSync()) return candidate;
      final parent = dir.parent;
      if (parent.path == dir.path) break;
      dir = parent;
    }
    throw FileSystemException('XSD schema file not found offline', path);
  }

  /// Validates a raw MusicXML string against the parsed XSD schema.
  XsdValidationResult validateXml(String xmlContent) {
    final XmlDocument document;
    try {
      document = XmlDocument.parse(xmlContent);
    } on XmlException catch (e) {
      return XsdValidationResult(
        errors: [
          XsdValidationError(path: '/', message: 'Malformed XML: ${e.message}'),
        ],
      );
    }
    return validateDocument(document);
  }

  /// Validates a parsed [XmlDocument] against the parsed XSD schema.
  XsdValidationResult validateDocument(XmlDocument document) {
    final errors = <XsdValidationError>[];
    final root = document.rootElement;
    final rootDecl = _schema.topLevelElements[root.name.local];
    if (rootDecl == null) {
      final allowed = _schema.topLevelElements.keys.join(', ');
      errors.add(
        XsdValidationError(
          path: '/${root.name.local}',
          message:
              'Unexpected root element <${root.name.local}>; expected one of: $allowed.',
        ),
      );
      return XsdValidationResult(errors: errors);
    }

    final idValues = <String>{};
    final idRefs = <({String path, String value})>[];

    _validateElement(
      element: root,
      decl: rootDecl,
      path: '/${root.name.local}',
      errors: errors,
      idValues: idValues,
      idRefs: idRefs,
    );

    for (final ref in idRefs) {
      if (!idValues.contains(ref.value)) {
        errors.add(
          XsdValidationError(
            path: ref.path,
            message: 'IDREF "${ref.value}" does not reference a declared ID.',
          ),
        );
      }
    }

    return XsdValidationResult(errors: errors);
  }

  void _validateElement({
    required XmlElement element,
    required _XsdElementDecl decl,
    required String path,
    required List<XsdValidationError> errors,
    required Set<String> idValues,
    required List<({String path, String value})> idRefs,
  }) {
    final typeName = decl.typeName;
    final inlineComplex = decl.inlineComplexType;
    final inlineSimple = decl.inlineSimpleType;

    final _XsdComplexType? complexType =
        inlineComplex ??
        (typeName != null ? _schema.complexTypes[typeName] : null);
    if (complexType != null) {
      _validateComplexElement(
        element: element,
        complexType: complexType,
        path: path,
        errors: errors,
        idValues: idValues,
        idRefs: idRefs,
      );
      return;
    }

    final _XsdSimpleType? simpleType =
        inlineSimple ??
        (typeName != null ? _schema.simpleTypes[typeName] : null);

    // Simple-typed element cannot have child elements or undeclared attributes.
    if (element.childElements.isNotEmpty) {
      errors.add(
        XsdValidationError(
          path: path,
          message:
              'Simple-type element <${element.name.local}> cannot contain child elements.',
        ),
      );
    }
    _validateAttributes(
      element: element,
      declaredAttributes: const {},
      path: path,
      errors: errors,
      idValues: idValues,
      idRefs: idRefs,
    );

    final textValue = element.innerText.trim();
    _validateSimpleValue(
      value: textValue,
      typeName: typeName ?? 'xs:string',
      simpleType: simpleType,
      path: path,
      errors: errors,
      idValues: idValues,
      idRefs: idRefs,
    );
  }

  void _validateComplexElement({
    required XmlElement element,
    required _XsdComplexType complexType,
    required String path,
    required List<XsdValidationError> errors,
    required Set<String> idValues,
    required List<({String path, String value})> idRefs,
  }) {
    _validateAttributes(
      element: element,
      declaredAttributes: complexType.attributes,
      path: path,
      errors: errors,
      idValues: idValues,
      idRefs: idRefs,
    );

    if (complexType.simpleContentBase != null) {
      if (element.childElements.isNotEmpty) {
        errors.add(
          XsdValidationError(
            path: path,
            message:
                'Simple-content element <${element.name.local}> cannot contain child elements.',
          ),
        );
      }
      final baseName = complexType.simpleContentBase!;
      _validateSimpleValue(
        value: element.innerText.trim(),
        typeName: baseName,
        simpleType: _schema.simpleTypes[baseName],
        path: path,
        errors: errors,
        idValues: idValues,
        idRefs: idRefs,
      );
      return;
    }

    // Element-only complex type: reject stray non-whitespace text nodes.
    for (final node in element.children) {
      if (node is XmlText && node.value.trim().isNotEmpty) {
        errors.add(
          XsdValidationError(
            path: path,
            message:
                'Unexpected character data "${node.value.trim()}" inside element-only <${element.name.local}>.',
          ),
        );
      }
    }

    final children = element.childElements.toList();
    final particle = complexType.particle;
    if (particle == null) {
      if (children.isNotEmpty) {
        errors.add(
          XsdValidationError(
            path: path,
            message:
                'Empty element <${element.name.local}> cannot contain child <${children.first.name.local}>.',
          ),
        );
      }
      return;
    }

    final tracker = _MatchTracker();
    final matched = _matchParticle(
      particle: particle,
      children: children,
      startIndex: 0,
      tracker: tracker,
    );

    if (matched == null) {
      final failIdx = tracker.furthestIndex.clamp(0, children.length);
      final expectedDesc = tracker.expectedAtFurthest.isEmpty
          ? 'schema sequence'
          : tracker.expectedAtFurthest.toSet().join(' | ');
      if (failIdx < children.length) {
        final badChild = children[failIdx];
        errors.add(
          XsdValidationError(
            path: path,
            message:
                'Invalid child <${badChild.name.local}> at position ${failIdx + 1} of <${element.name.local}>; expected: $expectedDesc.',
          ),
        );
      } else {
        errors.add(
          XsdValidationError(
            path: path,
            message:
                'Incomplete content in <${element.name.local}>; missing required child: $expectedDesc.',
          ),
        );
      }
      return;
    }

    // Validate each matched child element against its resolved declaration.
    for (int i = 0; i < children.length; i++) {
      final child = children[i];
      final childDecl = matched.assignedDecls[i];
      if (childDecl == null) {
        errors.add(
          XsdValidationError(
            path: '$path/${child.name.local}',
            message: 'Undeclared child element <${child.name.local}>.',
          ),
        );
        continue;
      }
      _validateElement(
        element: child,
        decl: childDecl,
        path: '$path/${child.name.local}[${i + 1}]',
        errors: errors,
        idValues: idValues,
        idRefs: idRefs,
      );
    }
  }

  void _validateAttributes({
    required XmlElement element,
    required Map<String, _XsdAttributeDecl> declaredAttributes,
    required String path,
    required List<XsdValidationError> errors,
    required Set<String> idValues,
    required List<({String path, String value})> idRefs,
  }) {
    final presentNames = <String>{};
    for (final attr in element.attributes) {
      final qName = attr.name.qualified;
      // Ignore XML namespace declarations and xsi: attributes.
      if (qName == 'xmlns' ||
          qName.startsWith('xmlns:') ||
          qName.startsWith('xsi:')) {
        continue;
      }
      presentNames.add(qName);
      final decl =
          declaredAttributes[qName] ?? declaredAttributes[attr.name.local];
      if (decl == null) {
        errors.add(
          XsdValidationError(
            path: '$path/@$qName',
            message:
                'Undeclared attribute "$qName" on <${element.name.local}>.',
          ),
        );
        continue;
      }
      _validateSimpleValue(
        value: attr.value,
        typeName: decl.typeName,
        simpleType: _schema.simpleTypes[decl.typeName],
        path: '$path/@$qName',
        errors: errors,
        idValues: idValues,
        idRefs: idRefs,
      );
    }

    for (final entry in declaredAttributes.entries) {
      if (entry.value.use == 'required' && !presentNames.contains(entry.key)) {
        errors.add(
          XsdValidationError(
            path: '$path/@${entry.key}',
            message:
                'Missing required attribute "${entry.key}" on <${element.name.local}>.',
          ),
        );
      }
    }
  }

  void _validateSimpleValue({
    required String value,
    required String typeName,
    required _XsdSimpleType? simpleType,
    required String path,
    required List<XsdValidationError> errors,
    required Set<String> idValues,
    required List<({String path, String value})> idRefs,
  }) {
    final baseType = simpleType?.baseType ?? typeName;

    // Built-in XSD primitive type checks.
    switch (baseType) {
      case 'xs:ID':
        final trimmed = value.trim();
        if (trimmed.isEmpty ||
            !RegExp(r'^[A-Za-z_][\w.-]*$').hasMatch(trimmed)) {
          errors.add(
            XsdValidationError(
              path: path,
              message: 'Invalid xs:ID value "$value".',
            ),
          );
        } else if (!idValues.add(trimmed)) {
          errors.add(
            XsdValidationError(
              path: path,
              message: 'Duplicate xs:ID value "$trimmed".',
            ),
          );
        }
        break;
      case 'xs:IDREF':
        final trimmed = value.trim();
        if (trimmed.isEmpty ||
            !RegExp(r'^[A-Za-z_][\w.-]*$').hasMatch(trimmed)) {
          errors.add(
            XsdValidationError(
              path: path,
              message: 'Invalid xs:IDREF value "$value".',
            ),
          );
        } else {
          idRefs.add((path: path, value: trimmed));
        }
        break;
      case 'xs:integer':
        if (int.tryParse(value.trim()) == null) {
          errors.add(
            XsdValidationError(
              path: path,
              message: 'Expected integer value for $typeName, got "$value".',
            ),
          );
          return;
        }
        break;
      case 'xs:positiveInteger':
        final parsedPos = int.tryParse(value.trim());
        if (parsedPos == null || parsedPos <= 0) {
          errors.add(
            XsdValidationError(
              path: path,
              message:
                  'Expected positiveInteger value for $typeName, got "$value".',
            ),
          );
          return;
        }
        break;
      case 'xs:nonNegativeInteger':
        final parsedNonNeg = int.tryParse(value.trim());
        if (parsedNonNeg == null || parsedNonNeg < 0) {
          errors.add(
            XsdValidationError(
              path: path,
              message:
                  'Expected nonNegativeInteger value for $typeName, got "$value".',
            ),
          );
          return;
        }
        break;
      case 'xs:decimal':
        if (double.tryParse(value.trim()) == null) {
          errors.add(
            XsdValidationError(
              path: path,
              message: 'Expected decimal value for $typeName, got "$value".',
            ),
          );
          return;
        }
        break;
      case 'xs:token':
        if (value.trim().isEmpty &&
            simpleType != null &&
            simpleType.enumerations.isNotEmpty) {
          // Handled by enumeration check below.
        }
        break;
      default:
        break;
    }

    if (simpleType == null) return;

    final normalized = value.trim();
    if (simpleType.enumerations.isNotEmpty &&
        !simpleType.enumerations.contains(normalized)) {
      errors.add(
        XsdValidationError(
          path: path,
          message:
              'Invalid value "$normalized" for type "$typeName"; allowed: ${simpleType.enumerations.join(', ')}.',
        ),
      );
    }

    if (simpleType.minInclusive != null) {
      final numVal = double.tryParse(normalized);
      if (numVal == null || numVal < simpleType.minInclusive!) {
        errors.add(
          XsdValidationError(
            path: path,
            message:
                'Value "$normalized" for "$typeName" is below minInclusive ${simpleType.minInclusive}.',
          ),
        );
      }
    }

    if (simpleType.maxInclusive != null) {
      final numVal = double.tryParse(normalized);
      if (numVal == null || numVal > simpleType.maxInclusive!) {
        errors.add(
          XsdValidationError(
            path: path,
            message:
                'Value "$normalized" for "$typeName" exceeds maxInclusive ${simpleType.maxInclusive}.',
          ),
        );
      }
    }

    if (simpleType.pattern != null &&
        !RegExp('^${simpleType.pattern!}\$').hasMatch(normalized)) {
      errors.add(
        XsdValidationError(
          path: path,
          message:
              'Value "$normalized" does not match pattern "${simpleType.pattern}" for "$typeName".',
        ),
      );
    }
  }

  /// Matches [children] starting at [startIndex] against [particle], requiring
  /// the entire remaining [children] slice to be consumed when matching top-level
  /// complexType content.
  _MatchOutcome? _matchParticle({
    required _XsdParticle particle,
    required List<XmlElement> children,
    required int startIndex,
    required _MatchTracker tracker,
  }) {
    final candidates = _matchParticlePartial(
      particle: particle,
      children: children,
      startIndex: startIndex,
      tracker: tracker,
    );
    for (final outcome in candidates) {
      if (outcome.nextIndex == children.length) {
        return outcome;
      }
      // Record unconsumed element at outcome.nextIndex as diagnostic if all
      // candidates fall short.
      tracker.recordFailure(outcome.nextIndex, '<end-of-element>');
    }
    return null;
  }

  /// Returns possible match outcomes from [startIndex], ordered greedily
  /// (most elements consumed first) while preserving backtracking candidates.
  List<_MatchOutcome> _matchParticlePartial({
    required _XsdParticle particle,
    required List<XmlElement> children,
    required int startIndex,
    required _MatchTracker tracker,
  }) {
    return _matchOccurrences(
      minOccurs: particle.minOccurs,
      maxOccurs: particle.maxOccurs,
      children: children,
      startIndex: startIndex,
      matchOnce: (idx) => _matchParticleSingle(
        particle: particle,
        children: children,
        startIndex: idx,
        tracker: tracker,
      ),
    );
  }

  List<_MatchOutcome> _matchOccurrences({
    required int minOccurs,
    required int? maxOccurs,
    required List<XmlElement> children,
    required int startIndex,
    required List<_MatchOutcome> Function(int idx) matchOnce,
  }) {
    var frontier = <_MatchOutcome>[
      _MatchOutcome(nextIndex: startIndex, assignedDecls: const {}),
    ];
    final accepted = <_MatchOutcome>[if (minOccurs == 0) ...frontier];

    int count = 0;
    while (maxOccurs == null || count < maxOccurs) {
      final nextFrontier = <_MatchOutcome>[];
      bool progressed = false;

      for (final state in frontier) {
        final singleMatches = matchOnce(state.nextIndex);
        for (final step in singleMatches) {
          final didAdvance = step.nextIndex > state.nextIndex;
          if (didAdvance) {
            progressed = true;
          }
          if (didAdvance || count < minOccurs) {
            nextFrontier.add(
              _MatchOutcome(
                nextIndex: step.nextIndex,
                assignedDecls: {...state.assignedDecls, ...step.assignedDecls},
              ),
            );
          }
        }
      }

      if (nextFrontier.isEmpty || (count >= minOccurs && !progressed)) {
        break;
      }

      // Deduplicate frontier at the same nextIndex to keep complexity bounded.
      final deduped = <int, _MatchOutcome>{};
      for (final s in nextFrontier) {
        deduped.putIfAbsent(s.nextIndex, () => s);
      }

      count++;
      frontier = deduped.values.toList();
      if (count >= minOccurs) {
        accepted.insertAll(0, frontier);
      }
    }

    if (count < minOccurs) {
      return const [];
    }

    final seenIdx = <int>{};
    return [
      for (final o in accepted)
        if (seenIdx.add(o.nextIndex)) o,
    ];
  }

  List<_MatchOutcome> _matchParticleSingle({
    required _XsdParticle particle,
    required List<XmlElement> children,
    required int startIndex,
    required _MatchTracker tracker,
  }) {
    if (particle is _XsdElementParticle) {
      if (startIndex < children.length &&
          children[startIndex].name.local == particle.decl.name) {
        return [
          _MatchOutcome(
            nextIndex: startIndex + 1,
            assignedDecls: {startIndex: particle.decl},
          ),
        ];
      }
      tracker.recordFailure(startIndex, '<${particle.decl.name}>');
      return const [];
    }

    if (particle is _XsdGroupRefParticle) {
      final group = _schema.groups[particle.refName];
      if (group == null) return const [];
      return _matchParticlePartial(
        particle: group,
        children: children,
        startIndex: startIndex,
        tracker: tracker,
      );
    }

    if (particle is _XsdChoiceParticle) {
      final results = <_MatchOutcome>[];
      for (final option in particle.items) {
        results.addAll(
          _matchParticlePartial(
            particle: option,
            children: children,
            startIndex: startIndex,
            tracker: tracker,
          ),
        );
      }
      // Deduplicate by nextIndex preserving order.
      final seen = <int>{};
      return [
        for (final r in results)
          if (seen.add(r.nextIndex)) r,
      ];
    }

    if (particle is _XsdSequenceParticle) {
      var outcomes = <_MatchOutcome>[
        _MatchOutcome(nextIndex: startIndex, assignedDecls: const {}),
      ];
      for (final item in particle.items) {
        final nextOutcomes = <_MatchOutcome>[];
        for (final current in outcomes) {
          final stepResults = _matchParticlePartial(
            particle: item,
            children: children,
            startIndex: current.nextIndex,
            tracker: tracker,
          );
          for (final step in stepResults) {
            nextOutcomes.add(
              _MatchOutcome(
                nextIndex: step.nextIndex,
                assignedDecls: {
                  ...current.assignedDecls,
                  ...step.assignedDecls,
                },
              ),
            );
          }
        }
        if (nextOutcomes.isEmpty) {
          return const [];
        }
        final seen = <int>{};
        outcomes = [
          for (final o in nextOutcomes)
            if (seen.add(o.nextIndex)) o,
        ];
      }
      return outcomes;
    }

    return const [];
  }
}

class _MatchTracker {
  int furthestIndex = -1;
  final List<String> expectedAtFurthest = [];

  void recordFailure(int index, String expected) {
    if (index > furthestIndex) {
      furthestIndex = index;
      expectedAtFurthest
        ..clear()
        ..add(expected);
    } else if (index == furthestIndex) {
      expectedAtFurthest.add(expected);
    }
  }
}

class _MatchOutcome {
  final int nextIndex;
  final Map<int, _XsdElementDecl> assignedDecls;

  const _MatchOutcome({required this.nextIndex, required this.assignedDecls});
}

// ---------------------------------------------------------------------------
// Internal XSD AST & Parser
// ---------------------------------------------------------------------------

class _XsdSchemaModel {
  final Map<String, _XsdSimpleType> simpleTypes;
  final Map<String, _XsdComplexType> complexTypes;
  final Map<String, _XsdParticle> groups;
  final Map<String, _XsdElementDecl> topLevelElements;

  const _XsdSchemaModel({
    required this.simpleTypes,
    required this.complexTypes,
    required this.groups,
    required this.topLevelElements,
  });
}

class _XsdSimpleType {
  final String? baseType;
  final Set<String> enumerations;
  final double? minInclusive;
  final double? maxInclusive;
  final String? pattern;

  const _XsdSimpleType({
    this.baseType,
    this.enumerations = const {},
    this.minInclusive,
    this.maxInclusive,
    this.pattern,
  });
}

class _XsdAttributeDecl {
  final String name;
  final String typeName;
  final String use;

  const _XsdAttributeDecl({
    required this.name,
    required this.typeName,
    this.use = 'optional',
  });
}

class _XsdComplexType {
  final _XsdParticle? particle;
  final Map<String, _XsdAttributeDecl> attributes;
  final String? simpleContentBase;

  const _XsdComplexType({
    this.particle,
    this.attributes = const {},
    this.simpleContentBase,
  });
}

class _XsdElementDecl {
  final String name;
  final String? typeName;
  final _XsdComplexType? inlineComplexType;
  final _XsdSimpleType? inlineSimpleType;

  const _XsdElementDecl({
    required this.name,
    this.typeName,
    this.inlineComplexType,
    this.inlineSimpleType,
  });
}

abstract class _XsdParticle {
  final int minOccurs;
  final int? maxOccurs;

  const _XsdParticle({required this.minOccurs, required this.maxOccurs});
}

class _XsdElementParticle extends _XsdParticle {
  final _XsdElementDecl decl;

  const _XsdElementParticle({
    required this.decl,
    required super.minOccurs,
    required super.maxOccurs,
  });
}

class _XsdSequenceParticle extends _XsdParticle {
  final List<_XsdParticle> items;

  const _XsdSequenceParticle({
    required this.items,
    required super.minOccurs,
    required super.maxOccurs,
  });
}

class _XsdChoiceParticle extends _XsdParticle {
  final List<_XsdParticle> items;

  const _XsdChoiceParticle({
    required this.items,
    required super.minOccurs,
    required super.maxOccurs,
  });
}

class _XsdGroupRefParticle extends _XsdParticle {
  final String refName;

  const _XsdGroupRefParticle({
    required this.refName,
    required super.minOccurs,
    required super.maxOccurs,
  });
}

class _XsdSchemaParser {
  _XsdSchemaModel parse(XmlDocument doc) {
    final schemaRoot = doc.rootElement;
    if (schemaRoot.name.local != 'schema') {
      throw const FormatException('XSD root element must be <xs:schema>.');
    }

    final simpleTypes = <String, _XsdSimpleType>{};
    final complexTypes = <String, _XsdComplexType>{};
    final groups = <String, _XsdParticle>{};
    final topLevelElements = <String, _XsdElementDecl>{};

    for (final child in schemaRoot.childElements) {
      final local = child.name.local;
      final name = child.getAttribute('name');
      if (local == 'simpleType' && name != null) {
        simpleTypes[name] = _parseSimpleType(child);
      } else if (local == 'complexType' && name != null) {
        complexTypes[name] = _parseComplexType(child);
      } else if (local == 'group' && name != null) {
        final particle = _parseGroupDefinition(child);
        if (particle != null) {
          groups[name] = particle;
        }
      } else if (local == 'element' && name != null) {
        topLevelElements[name] = _parseElementDecl(child);
      }
    }

    return _XsdSchemaModel(
      simpleTypes: simpleTypes,
      complexTypes: complexTypes,
      groups: groups,
      topLevelElements: topLevelElements,
    );
  }

  _XsdSimpleType _parseSimpleType(XmlElement node) {
    final restriction = node.childElements
        .where((e) => e.name.local == 'restriction')
        .firstOrNull;
    if (restriction == null) {
      return const _XsdSimpleType();
    }
    final baseType = restriction.getAttribute('base');
    final enums = <String>{};
    double? minInclusive;
    double? maxInclusive;
    String? pattern;

    for (final facet in restriction.childElements) {
      final local = facet.name.local;
      final value = facet.getAttribute('value');
      if (value == null) continue;
      if (local == 'enumeration') {
        enums.add(value);
      } else if (local == 'minInclusive') {
        minInclusive = double.tryParse(value);
      } else if (local == 'maxInclusive') {
        maxInclusive = double.tryParse(value);
      } else if (local == 'pattern') {
        pattern = value;
      }
    }

    return _XsdSimpleType(
      baseType: baseType,
      enumerations: enums,
      minInclusive: minInclusive,
      maxInclusive: maxInclusive,
      pattern: pattern,
    );
  }

  _XsdParticle? _parseGroupDefinition(XmlElement groupNode) {
    for (final child in groupNode.childElements) {
      if (child.name.local == 'sequence' || child.name.local == 'choice') {
        return _parseParticle(child);
      }
    }
    return null;
  }

  _XsdComplexType _parseComplexType(XmlElement node) {
    final attributes = <String, _XsdAttributeDecl>{};
    _XsdParticle? particle;
    String? simpleContentBase;

    for (final child in node.childElements) {
      final local = child.name.local;
      if (local == 'attribute') {
        final attr = _parseAttributeDecl(child);
        if (attr != null) attributes[attr.name] = attr;
      } else if (local == 'sequence' || local == 'choice' || local == 'group') {
        particle = _parseParticle(child);
      } else if (local == 'simpleContent') {
        final ext = child.childElements
            .where((e) => e.name.local == 'extension')
            .firstOrNull;
        if (ext != null) {
          simpleContentBase = ext.getAttribute('base') ?? 'xs:string';
          for (final extChild in ext.childElements) {
            if (extChild.name.local == 'attribute') {
              final attr = _parseAttributeDecl(extChild);
              if (attr != null) attributes[attr.name] = attr;
            }
          }
        }
      }
    }

    return _XsdComplexType(
      particle: particle,
      attributes: attributes,
      simpleContentBase: simpleContentBase,
    );
  }

  _XsdAttributeDecl? _parseAttributeDecl(XmlElement node) {
    final name = node.getAttribute('name');
    if (name == null) return null;
    final typeName = node.getAttribute('type') ?? 'xs:string';
    final use = node.getAttribute('use') ?? 'optional';
    return _XsdAttributeDecl(name: name, typeName: typeName, use: use);
  }

  _XsdElementDecl _parseElementDecl(XmlElement node) {
    final name = node.getAttribute('name') ?? '';
    final typeName = node.getAttribute('type');
    _XsdComplexType? inlineComplex;
    _XsdSimpleType? inlineSimple;

    for (final child in node.childElements) {
      if (child.name.local == 'complexType') {
        inlineComplex = _parseComplexType(child);
      } else if (child.name.local == 'simpleType') {
        inlineSimple = _parseSimpleType(child);
      }
    }

    return _XsdElementDecl(
      name: name,
      typeName: typeName,
      inlineComplexType: inlineComplex,
      inlineSimpleType: inlineSimple,
    );
  }

  _XsdParticle _parseParticle(XmlElement node) {
    final minOccurs = int.tryParse(node.getAttribute('minOccurs') ?? '1') ?? 1;
    final maxAttr = node.getAttribute('maxOccurs') ?? '1';
    final int? maxOccurs = maxAttr == 'unbounded'
        ? null
        : (int.tryParse(maxAttr) ?? 1);

    final local = node.name.local;
    if (local == 'element') {
      return _XsdElementParticle(
        decl: _parseElementDecl(node),
        minOccurs: minOccurs,
        maxOccurs: maxOccurs,
      );
    }

    if (local == 'group') {
      return _XsdGroupRefParticle(
        refName: node.getAttribute('ref') ?? '',
        minOccurs: minOccurs,
        maxOccurs: maxOccurs,
      );
    }

    final items = <_XsdParticle>[];
    for (final child in node.childElements) {
      final childLocal = child.name.local;
      if (childLocal == 'element' ||
          childLocal == 'sequence' ||
          childLocal == 'choice' ||
          childLocal == 'group') {
        items.add(_parseParticle(child));
      }
    }

    if (local == 'choice') {
      return _XsdChoiceParticle(
        items: items,
        minOccurs: minOccurs,
        maxOccurs: maxOccurs,
      );
    }

    return _XsdSequenceParticle(
      items: items,
      minOccurs: minOccurs,
      maxOccurs: maxOccurs,
    );
  }
}
