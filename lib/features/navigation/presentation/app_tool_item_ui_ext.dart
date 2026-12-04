import '../../../core/design_system/studio_design_system.dart';
import '../domain/app_tool_item.dart';

StudioIconId _resolveToolIcon(String iconKey) {
  switch (iconKey) {
    case 'album':
      return StudioIconId.moduleDjConsole;
    case 'av_timer':
      return StudioIconId.moduleMetronome;
    case 'compare_arrows':
      return StudioIconId.modulePatchbay;
    case 'edit_note':
      return StudioIconId.moduleScoreEditor;
    case 'fiber_manual_record':
      return StudioIconId.transportRecord;
    case 'file_upload':
      return StudioIconId.fileOpen;
    case 'fitness_center':
      return StudioIconId.modulePedagogy;
    case 'graphic_eq':
      return StudioIconId.moduleSpectrogram;
    case 'history_edu':
      return StudioIconId.modulePedagogy;
    case 'library_music':
      return StudioIconId.fileFolder;
    case 'menu_book':
      return StudioIconId.moduleScoreSheet;
    case 'mic':
    case 'mic_external_on':
    case 'mic_external_on_outlined':
      return StudioIconId.audioMicOn;
    case 'music_note':
      return StudioIconId.fileMusicXmlMidi;
    case 'piano':
      return StudioIconId.modulePianoRoll;
    case 'picture_as_pdf':
      return StudioIconId.fileExportPdf;
    case 'school':
      return StudioIconId.modulePedagogy;
    case 'science':
      return StudioIconId.moduleChordAnalyzer;
    case 'settings':
      return StudioIconId.uiSettings;
    case 'touch_app':
      return StudioIconId.moduleMetronome;
    case 'waves':
      return StudioIconId.moduleDrone;
    case 'tune':
    default:
      return StudioIconId.moduleTuner;
  }
}

/// Extensión de presentación para resolver el icono canónico de [AppToolCategory].
extension AppToolCategoryUiExt on AppToolCategory {
  StudioIconId get studioIconId => _resolveToolIcon(iconKey);
}

/// Extensión de presentación para resolver el icono canónico de [AppToolItem].
extension AppToolItemUiExt on AppToolItem {
  StudioIconId get studioIconId => _resolveToolIcon(iconKey);
}
