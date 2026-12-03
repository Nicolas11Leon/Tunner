import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import 'package:flutter/services.dart';
import '../domain/dj_action.dart';
import '../domain/dj_keymap_profile_entity.dart';
import 'dj_console_view_model.dart';

/// Modal interactivo que despliega un teclado QWERTY físico renderizado para mapear controles DJ.
///
/// Permite al usuario visualizar las teclas mapeadas por color (Deck A en cian, Deck B en ámbar,
/// Mezclador en verde, FX en púrpura), cargar perfiles de la industria (VirtualDJ, Traktor, Serato),
/// y reasignar teclas con un clic.
class DjInteractiveKeymapVisualizerModal extends StatefulWidget {
  final DjConsoleViewModel viewModel;
  final TunnerThemePalette palette;

  const DjInteractiveKeymapVisualizerModal({
    super.key,
    required this.viewModel,
    required this.palette,
  });

  static Future<void> show(
    BuildContext context,
    DjConsoleViewModel viewModel,
    TunnerThemePalette palette,
  ) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => DjInteractiveKeymapVisualizerModal(
        viewModel: viewModel,
        palette: palette,
      ),
    );
  }

  @override
  State<DjInteractiveKeymapVisualizerModal> createState() =>
      _DjInteractiveKeymapVisualizerModalState();
}

class _DjInteractiveKeymapVisualizerModalState
    extends State<DjInteractiveKeymapVisualizerModal> {
  String? _selectedKey;
  String? _lastKeyPressed;

  // QWERTY physical keyboard layout rows: [keyLabel, displayLabel, flexWidth]
  static const List<List<_KeyDef>> _keyboardRows = [
    // Number Row
    [
      _KeyDef('Backquote', '`', 10),
      _KeyDef('Digit 1', '1', 10),
      _KeyDef('Digit 2', '2', 10),
      _KeyDef('Digit 3', '3', 10),
      _KeyDef('Digit 4', '4', 10),
      _KeyDef('Digit 5', '5', 10),
      _KeyDef('Digit 6', '6', 10),
      _KeyDef('Digit 7', '7', 10),
      _KeyDef('Digit 8', '8', 10),
      _KeyDef('Digit 9', '9', 10),
      _KeyDef('Digit 0', '0', 10),
      _KeyDef('Minus', '-', 10),
      _KeyDef('Equal', '=', 10),
      _KeyDef('Backspace', 'BACKSPACE', 16),
    ],
    // Row 1 (Tab / QWERTY)
    [
      _KeyDef('Tab', 'TAB', 15),
      _KeyDef('Key Q', 'Q', 10),
      _KeyDef('Key W', 'W', 10),
      _KeyDef('Key E', 'E', 10),
      _KeyDef('Key R', 'R', 10),
      _KeyDef('Key T', 'T', 10),
      _KeyDef('Key Y', 'Y', 10),
      _KeyDef('Key U', 'U', 10),
      _KeyDef('Key I', 'I', 10),
      _KeyDef('Key O', 'O', 10),
      _KeyDef('Key P', 'P', 10),
      _KeyDef('Bracket Left', '[', 10),
      _KeyDef('Bracket Right', ']', 10),
      _KeyDef('Backslash', r'\', 11),
    ],
    // Row 2 (Caps / ASDF)
    [
      _KeyDef('CapsLock', 'CAPS', 18),
      _KeyDef('Key A', 'A', 10),
      _KeyDef('Key S', 'S', 10),
      _KeyDef('Key D', 'D', 10),
      _KeyDef('Key F', 'F', 10),
      _KeyDef('Key G', 'G', 10),
      _KeyDef('Key H', 'H', 10),
      _KeyDef('Key J', 'J', 10),
      _KeyDef('Key K', 'K', 10),
      _KeyDef('Key L', 'L', 10),
      _KeyDef('Semicolon', ';', 10),
      _KeyDef('Quote', "'", 10),
      _KeyDef('Enter', 'ENTER', 22),
    ],
    // Row 3 (Shift / ZXCV)
    [
      _KeyDef('ShiftLeft', 'SHIFT', 24),
      _KeyDef('Key Z', 'Z', 10),
      _KeyDef('Key X', 'X', 10),
      _KeyDef('Key C', 'C', 10),
      _KeyDef('Key V', 'V', 10),
      _KeyDef('Key B', 'B', 10),
      _KeyDef('Key N', 'N', 10),
      _KeyDef('Key M', 'M', 10),
      _KeyDef('Comma', ',', 10),
      _KeyDef('Period', '.', 10),
      _KeyDef('Slash', '/', 10),
      _KeyDef('ShiftRight', 'SHIFT', 26),
    ],
    // Row 4 (Spacebar)
    [
      _KeyDef('ControlLeft', 'CTRL', 15),
      _KeyDef('AltLeft', 'ALT', 15),
      _KeyDef('Space', 'SPACEBAR', 70),
      _KeyDef('AltRight', 'ALT', 15),
      _KeyDef('ControlRight', 'CTRL', 15),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final palette = widget.palette;
    final vm = widget.viewModel;
    final profile = vm.keymapProfile;

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          final clean = DjKeymapProfileEntity.cleanKeyLabel(
            event.logicalKey.keyLabel.isNotEmpty
                ? event.logicalKey.keyLabel
                : (event.logicalKey.debugName ?? ''),
          );
          setState(() {
            _lastKeyPressed = clean;
          });
        }
        return KeyEventResult.ignored;
      },
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Container(
          width: 960,
          decoration: BoxDecoration(
            color: tokens.panelBackground,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.borderHairline, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.8),
                blurRadius: 30,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              _buildHeader(context, profile, palette),

              // Preset Selector Bar & Legend
              _buildPresetsAndLegendBar(vm),

              // Interactive QWERTY Keyboard Canvas
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: _buildVisualKeyboard(profile),
              ),

              // Action Remap Inspector for Selected Key
              if (_selectedKey != null) ...[
                _buildKeyAssignerSection(profile, vm),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Haz clic en cualquier tecla para ver o modificar su acción asignada',
                    style: TextStyle(
                      color: palette.textMutedColor,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],

              // Footer Controls
              _buildFooter(context, vm),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    DjKeymapProfileEntity profile,
    TunnerThemePalette palette,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: tokens.panelHeaderBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: tokens.accentPrimary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: StudioIcon(
              StudioIconId.uiSettings,
              color: tokens.accentPrimary,
              size: 20,
              tintCustomAsset: true,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Configurador Interactivo de Teclado QWERTY',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Perfil Activo: ${profile.name} (${profile.keyBindings.length} atajos asignados)',
                  style: TextStyle(color: tokens.textSecondary, fontSize: 11),
                ),
              ],
            ),
          ),
          if (_lastKeyPressed != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: tokens.accentSuccess.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: tokens.accentSuccess.withValues(alpha: 0.5),
                ),
              ),
              child: Text(
                'ÚLTIMA TECLA: $_lastKeyPressed',
                style: TextStyle(
                  color: tokens.accentSuccess,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          IconButton(
            icon: StudioIcon(
              StudioIconId.uiCloseConfirm,
              color: tokens.textSecondary,
              size: 20,
              tintCustomAsset: true,
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildPresetsAndLegendBar(DjConsoleViewModel vm) {
    final tokens = StudioThemeScope.tokensOf(context);
    final presets = DjKeymapProfileEntity.factoryProfiles();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      color: tokens.panelHeaderBackground,
      child: Row(
        children: [
          Text(
            'Presets Estándar:',
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: presets.map((preset) {
                  final isCurrent = vm.keymapProfile.id == preset.id;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: OutlinedButton(
                      key: Key('preset_${preset.id}'),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: isCurrent
                            ? tokens.elevatedSurface
                            : Colors.transparent,
                        foregroundColor: isCurrent
                            ? tokens.accentPrimary
                            : tokens.textSecondary,
                        side: BorderSide(
                          color: isCurrent
                              ? tokens.accentPrimary
                              : tokens.borderHairline,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        vm.setKeymapProfile(preset);
                        setState(() {});
                      },
                      child: Text(preset.name, style: TextStyle(fontSize: 11)),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          // Legend Color Indicators
          _buildLegendChip('Deck A', tokens.accentPrimary),
          const SizedBox(width: 6),
          _buildLegendChip('Deck B', tokens.accentWarning),
          const SizedBox(width: 6),
          _buildLegendChip('Crossfader', tokens.accentSuccess),
        ],
      ),
    );
  }

  Widget _buildLegendChip(String label, Color color) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(color: tokens.textSecondary, fontSize: 10),
        ),
      ],
    );
  }

  Widget _buildVisualKeyboard(DjKeymapProfileEntity profile) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.inputSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.elevatedSurface),
      ),
      child: Column(
        children: _keyboardRows.map((row) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: row.map((keyDef) {
                return Expanded(
                  flex: keyDef.flexWidth,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2.5),
                    child: _buildKeyWidget(keyDef, profile),
                  ),
                );
              }).toList(),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildKeyWidget(_KeyDef keyDef, DjKeymapProfileEntity profile) {
    final tokens = StudioThemeScope.tokensOf(context);
    final action = profile.resolveAction(keyDef.keyId);
    final isSelected = _selectedKey == keyDef.keyId;

    Color keyColor;
    Color textColor = Colors.white;
    String actionLabel = '';

    if (action != null) {
      if (action.name.startsWith('deckA')) {
        keyColor = tokens.accentPrimary.withValues(alpha: 0.25);
        textColor = tokens.accentPrimary;
        actionLabel = action.displayName.replaceAll('Deck A: ', '');
      } else if (action.name.startsWith('deckB')) {
        keyColor = tokens.accentWarning.withValues(alpha: 0.25);
        textColor = tokens.accentWarning;
        actionLabel = action.displayName.replaceAll('Deck B: ', '');
      } else {
        keyColor = tokens.accentSuccess.withValues(alpha: 0.25);
        textColor = tokens.accentSuccess;
        actionLabel = action.displayName;
      }
    } else {
      keyColor = tokens.panelBackground;
      textColor = tokens.textMuted;
    }

    if (isSelected) {
      keyColor = tokens.accentWarning.withValues(alpha: 0.35);
      textColor = tokens.accentWarning;
    }

    return InkWell(
      key: Key('key_${keyDef.keyId}'),
      onTap: () {
        setState(() {
          _selectedKey = keyDef.keyId;
        });
      },
      borderRadius: BorderRadius.circular(6),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        decoration: BoxDecoration(
          color: keyColor,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected
                ? tokens.accentWarning
                : (action != null
                      ? textColor.withValues(alpha: 0.6)
                      : tokens.borderHairline),
            width: isSelected ? 2.0 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: tokens.accentWarning.withValues(alpha: 0.3),
                    blurRadius: 8,
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              keyDef.displayLabel,
              style: TextStyle(
                color: textColor,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (actionLabel.isNotEmpty) ...[
              const SizedBox(height: 1),
              Text(
                actionLabel,
                style: TextStyle(
                  color: textColor.withValues(alpha: 0.85),
                  fontSize: 7.5,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildKeyAssignerSection(
    DjKeymapProfileEntity profile,
    DjConsoleViewModel vm,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    final currentAction = profile.resolveAction(_selectedKey!);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderHairline),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: tokens.accentWarning.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: tokens.accentWarning),
            ),
            child: Text(
              'TECLA [$_selectedKey]',
              style: TextStyle(
                color: tokens.accentWarning,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<DjAction>(
                value: currentAction,
                hint: Text(
                  'Seleccionar Acción para asignar a esta tecla...',
                  style: TextStyle(color: tokens.textSecondary, fontSize: 12),
                ),
                dropdownColor: tokens.elevatedSurface,
                isExpanded: true,
                items: DjAction.values.map((action) {
                  return DropdownMenuItem<DjAction>(
                    value: action,
                    child: Text(
                      '[${action.category}] ${action.displayName}',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  );
                }).toList(),
                onChanged: (newAction) {
                  if (newAction != null && _selectedKey != null) {
                    unawaited(vm.bindKey(_selectedKey!, newAction));
                    setState(() {});
                  }
                },
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (currentAction != null) ...[
            TextButton.icon(
              onPressed: () {
                final updated = profile.unbindKey(_selectedKey!);
                vm.setKeymapProfile(updated);
                setState(() {});
              },
              icon: StudioIcon(
                StudioIconId.uiCloseConfirm,
                color: tokens.accentDanger,
                size: 16,
                tintCustomAsset: true,
              ),
              label: Text(
                'Desvincular',
                style: TextStyle(color: tokens.accentDanger, fontSize: 12),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFooter(BuildContext context, DjConsoleViewModel vm) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: tokens.panelHeaderBackground,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
        border: Border(top: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          OutlinedButton.icon(
            key: const Key('reset_keymap_visualizer_btn'),
            onPressed: () {
              unawaited(vm.resetKeymapToDefault());
              setState(() {});
            },
            icon: StudioIcon(
              StudioIconId.uiPower,
              size: 16,
              tintCustomAsset: true,
            ),
            label: Text(
              'Restablecer a Valores de Fábrica',
              style: TextStyle(fontSize: 12),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: tokens.textSecondary,
              side: BorderSide(color: tokens.borderHairline),
            ),
          ),
          ElevatedButton(
            key: const Key('close_keymap_visualizer_btn'),
            onPressed: () => Navigator.of(context).pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: tokens.accentPrimary,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            ),
            child: Text(
              'Guardar y Cerrar',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyDef {
  final String keyId;
  final String displayLabel;
  final int flexWidth;

  const _KeyDef(this.keyId, this.displayLabel, this.flexWidth);
}
