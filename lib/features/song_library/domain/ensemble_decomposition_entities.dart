import 'package:tunner/core/music_domain/instrument_part_entity.dart';
export 'package:tunner/core/music_domain/instrument_part_entity.dart';

import '../../instrument/domain/instrument_profile_entity.dart';

/// Configuracion de un instrumento participante en la descomposicion de una obra.
class EnsembleSlotEntity {
  final String slotId;
  final InstrumentProfileEntity instrument;
  final EnsembleVoiceRole role;

  const EnsembleSlotEntity({
    required this.slotId,
    required this.instrument,
    required this.role,
  });

  EnsembleSlotEntity copyWith({
    String? slotId,
    InstrumentProfileEntity? instrument,
    EnsembleVoiceRole? role,
  }) {
    return EnsembleSlotEntity(
      slotId: slotId ?? this.slotId,
      instrument: instrument ?? this.instrument,
      role: role ?? this.role,
    );
  }

  /// Infere el rol armonico mas natural segun la clave y posicion en el ensamble.
  static EnsembleVoiceRole inferRoleForInstrument(
    InstrumentProfileEntity inst, {
    required int index,
  }) {
    if (inst.clef == InstrumentClef.grandStaff ||
        inst.id == 'piano' ||
        inst.id == 'grand_piano') {
      return EnsembleVoiceRole.fullPolyphonic;
    }
    if (inst.clef == InstrumentClef.bass) {
      return EnsembleVoiceRole.bassLine;
    }
    if (index == 0) {
      return EnsembleVoiceRole.sopranoLead;
    }
    return EnsembleVoiceRole.innerHarmony;
  }
}

/// Plantilla preconfigurada de ensamble instrumental.
class EnsemblePresetEntity {
  final String id;
  final String name;
  final String description;
  final List<EnsembleSlotEntity> slots;

  const EnsemblePresetEntity({
    required this.id,
    required this.name,
    required this.description,
    required this.slots,
  });

  static const List<EnsemblePresetEntity> standardPresets = [
    EnsemblePresetEntity(
      id: 'duo_violin_piano',
      name: 'Duo Solista y Piano',
      description:
          'Violin en Clave de Sol + Piano en Gran Pentagrama (Sol y Fa)',
      slots: [
        EnsembleSlotEntity(
          slotId: 'violin_lead',
          instrument: InstrumentProfileEntity.violin,
          role: EnsembleVoiceRole.sopranoLead,
        ),
        EnsembleSlotEntity(
          slotId: 'piano_grand',
          instrument: InstrumentProfileEntity.grandPiano,
          role: EnsembleVoiceRole.fullPolyphonic,
        ),
      ],
    ),
    EnsemblePresetEntity(
      id: 'trio_chamber',
      name: 'Trio de Camara',
      description:
          'Flauta, Clarinete en Sib transpuesto y Violonchelo en Clave de Fa',
      slots: [
        EnsembleSlotEntity(
          slotId: 'flute_lead',
          instrument: InstrumentProfileEntity.flute,
          role: EnsembleVoiceRole.sopranoLead,
        ),
        EnsembleSlotEntity(
          slotId: 'clarinet_harmony',
          instrument: InstrumentProfileEntity.bbClarinet,
          role: EnsembleVoiceRole.innerHarmony,
        ),
        EnsembleSlotEntity(
          slotId: 'cello_bass',
          instrument: InstrumentProfileEntity.cello,
          role: EnsembleVoiceRole.bassLine,
        ),
      ],
    ),
    EnsemblePresetEntity(
      id: 'quartet_orchestral',
      name: 'Cuarteto Academico',
      description: 'Violin, Oboe, Corno en Fa y Violonchelo',
      slots: [
        EnsembleSlotEntity(
          slotId: 'violin_lead',
          instrument: InstrumentProfileEntity.violin,
          role: EnsembleVoiceRole.sopranoLead,
        ),
        EnsembleSlotEntity(
          slotId: 'oboe_harmony',
          instrument: InstrumentProfileEntity.oboe,
          role: EnsembleVoiceRole.innerHarmony,
        ),
        EnsembleSlotEntity(
          slotId: 'horn_harmony',
          instrument: InstrumentProfileEntity.fHorn,
          role: EnsembleVoiceRole.innerHarmony,
        ),
        EnsembleSlotEntity(
          slotId: 'cello_bass',
          instrument: InstrumentProfileEntity.cello,
          role: EnsembleVoiceRole.bassLine,
        ),
      ],
    ),
    EnsemblePresetEntity(
      id: 'band_winds_brass',
      name: 'Ensamble de Vientos y Metales',
      description: 'Trompeta Sib, Saxo Alto Mib, Trombon, Tuba y Piano',
      slots: [
        EnsembleSlotEntity(
          slotId: 'trumpet_lead',
          instrument: InstrumentProfileEntity.bbTrumpet,
          role: EnsembleVoiceRole.sopranoLead,
        ),
        EnsembleSlotEntity(
          slotId: 'alto_sax_harmony',
          instrument: InstrumentProfileEntity.ebAltoSax,
          role: EnsembleVoiceRole.innerHarmony,
        ),
        EnsembleSlotEntity(
          slotId: 'trombone_bass',
          instrument: InstrumentProfileEntity.trombone,
          role: EnsembleVoiceRole.bassLine,
        ),
        EnsembleSlotEntity(
          slotId: 'tuba_bass',
          instrument: InstrumentProfileEntity.tuba,
          role: EnsembleVoiceRole.bassLine,
        ),
        EnsembleSlotEntity(
          slotId: 'piano_grand',
          instrument: InstrumentProfileEntity.grandPiano,
          role: EnsembleVoiceRole.fullPolyphonic,
        ),
      ],
    ),
  ];
}
