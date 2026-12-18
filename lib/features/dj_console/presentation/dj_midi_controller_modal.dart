import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../domain/dj_action.dart';
import '../domain/dj_midi_mapping_entity.dart';
import 'dj_console_view_model.dart';

/// Interactive modal for connecting external USB MIDI DJ controllers,
/// running MIDI Learn capture, resolving conflicts, and saving profiles.
class DjMidiControllerModal extends StatefulWidget {
  final DjConsoleViewModel viewModel;
  final TunnerThemePalette palette;

  const DjMidiControllerModal({
    super.key,
    required this.viewModel,
    required this.palette,
  });

  static Future<void> show(
    BuildContext context,
    DjConsoleViewModel viewModel,
    TunnerThemePalette palette,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          DjMidiControllerModal(viewModel: viewModel, palette: palette),
    );
  }

  static Widget buildOpenButton(
    BuildContext context,
    DjConsoleViewModel viewModel,
    TunnerThemePalette palette,
    Color accentColor,
  ) {
    return OutlinedButton.icon(
      key: const Key('open_midi_controller_btn'),
      onPressed: () => show(context, viewModel, palette),
      icon: StudioIcon(
        StudioIconId.uiCustomizations,
        size: 15,
        color: accentColor,
      ),
      label: const Text('MIDI USB', style: TextStyle(fontSize: 12)),
      style: OutlinedButton.styleFrom(
        foregroundColor: accentColor,
        side: BorderSide(color: accentColor),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
    );
  }

  @override
  State<DjMidiControllerModal> createState() => _DjMidiControllerModalState();
}

class _DjMidiControllerModalState extends State<DjMidiControllerModal> {
  String _selectedCategory = 'Continuos';

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final vm = widget.viewModel;
    final categories = [
      'Continuos',
      'Deck A',
      'Deck B',
      'Crossfader',
      'Master',
    ];

    return AnimatedBuilder(
      animation: vm,
      builder: (context, _) {
        final profile = vm.midiProfile;
        return Container(
          height: MediaQuery.of(context).size.height * 0.85,
          decoration: BoxDecoration(
            color: palette.scaffoldBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            border: Border.all(
              color: palette.staffLinesColor.withValues(alpha: 0.25),
            ),
          ),
          child: Column(
            children: [
              _buildHeader(context, vm, palette),
              Divider(
                height: 1,
                color: palette.staffLinesColor.withValues(alpha: 0.2),
              ),
              _buildDeviceAndProfileBar(context, vm, profile, palette),
              if (vm.isMidiLearnActive || vm.pendingMidiConflict != null)
                _buildLearnBanner(vm, palette),
              _buildCategoryChips(categories, palette),
              Expanded(
                child: _selectedCategory == 'Continuos'
                    ? _buildContinuousList(vm, profile, palette)
                    : _buildDiscreteList(vm, profile, palette),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context,
    DjConsoleViewModel vm,
    TunnerThemePalette palette,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          StudioIcon(
            StudioIconId.uiCustomizations,
            color: palette.primaryAccent,
            size: 22,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Controladores MIDI USB y MIDI Learn',
                  style: TextStyle(
                    color: palette.textColor,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Mapea jog wheels, faders, knobs y pads con perfiles guardables',
                  style: TextStyle(color: palette.textMutedColor, fontSize: 11),
                ),
              ],
            ),
          ),
          TextButton.icon(
            key: const Key('reset_midi_profile_btn'),
            onPressed: () => unawaited(vm.resetMidiProfileToDefault()),
            icon: StudioIcon(
              StudioIconId.uiAutomations,
              size: 16,
              color: palette.secondaryAccent,
            ),
            label: const Text('Restablecer', style: TextStyle(fontSize: 12)),
            style: TextButton.styleFrom(
              foregroundColor: palette.secondaryAccent,
            ),
          ),
          IconButton(
            icon: StudioIcon(
              StudioIconId.uiCloseConfirm,
              color: palette.textColor,
              size: 20,
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceAndProfileBar(
    BuildContext context,
    DjConsoleViewModel vm,
    DjMidiProfileEntity profile,
    TunnerThemePalette palette,
  ) {
    final devices = vm.midiDevices;
    final profiles = vm.savedMidiProfiles;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Device status & refresh
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: palette.cardBackground,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: vm.connectedMidiDevices.isNotEmpty
                    ? Colors.greenAccent.withValues(alpha: 0.6)
                    : palette.staffLinesColor.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: vm.connectedMidiDevices.isNotEmpty
                        ? Colors.greenAccent
                        : palette.textMutedColor,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  devices.isEmpty
                      ? 'Sin dispositivos MIDI USB'
                      : '${vm.connectedMidiDevices.length}/${devices.length} USB conectado',
                  style: TextStyle(color: palette.textColor, fontSize: 12),
                ),
                const SizedBox(width: 6),
                if (devices.isNotEmpty)
                  InkWell(
                    key: const Key('toggle_first_midi_device_btn'),
                    onTap: () {
                      final first = devices.first;
                      if (first.isConnected) {
                        unawaited(vm.disconnectMidiDevice(first.id));
                      } else {
                        unawaited(vm.connectMidiDevice(first.id));
                      }
                    },
                    child: Text(
                      devices.first.isConnected ? 'Desconectar' : 'Conectar',
                      style: TextStyle(
                        color: palette.primaryAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                InkWell(
                  key: const Key('refresh_midi_devices_btn'),
                  onTap: () => unawaited(vm.refreshMidiDevices()),
                  child: StudioIcon(
                    StudioIconId.uiAutomations,
                    size: 16,
                    color: palette.textMutedColor,
                  ),
                ),
              ],
            ),
          ),

          // Profile selector dropdown
          DropdownButton<String>(
            key: const Key('midi_profile_dropdown'),
            value: profiles.any((p) => p.id == profile.id)
                ? profile.id
                : (profiles.isNotEmpty ? profiles.first.id : null),
            dropdownColor: palette.cardBackground,
            style: TextStyle(color: palette.textColor, fontSize: 12),
            items: profiles
                .map(
                  (p) => DropdownMenuItem<String>(
                    value: p.id,
                    child: Text(p.name),
                  ),
                )
                .toList(),
            onChanged: (selectedId) {
              if (selectedId == null) return;
              final found = profiles
                  .where((p) => p.id == selectedId)
                  .firstOrNull;
              if (found != null) {
                unawaited(vm.selectMidiProfile(found));
              }
            },
          ),

          // Save profile button
          OutlinedButton.icon(
            key: const Key('save_midi_profile_btn'),
            onPressed: () => _promptSaveProfile(context, vm, palette),
            icon: StudioIcon(
              StudioIconId.fileSave,
              size: 15,
              color: palette.primaryAccent,
            ),
            label: const Text('Guardar Perfil', style: TextStyle(fontSize: 12)),
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.primaryAccent,
              side: BorderSide(color: palette.primaryAccent),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLearnBanner(DjConsoleViewModel vm, TunnerThemePalette palette) {
    final conflict = vm.pendingMidiConflict;
    if (conflict != null) {
      return Container(
        key: const Key('midi_conflict_banner'),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.amber),
        ),
        child: Row(
          children: [
            const StudioIcon(
              StudioIconId.uiSettings,
              color: Colors.amber,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Conflicto en ${conflict.controlKey}: ya asignado a "${conflict.existingBinding.targetDisplayName}".',
                style: TextStyle(color: palette.textColor, fontSize: 12),
              ),
            ),
            TextButton(
              key: const Key('midi_conflict_replace_btn'),
              onPressed: () => vm.resolveMidiConflict(
                DjMidiConflictResolution.replaceExisting,
              ),
              child: const Text('Reemplazar'),
            ),
            TextButton(
              key: const Key('midi_conflict_keep_btn'),
              onPressed: () =>
                  vm.resolveMidiConflict(DjMidiConflictResolution.keepExisting),
              child: const Text('Conservar'),
            ),
          ],
        ),
      );
    }

    final targetName =
        vm.pendingMidiLearnParam?.displayName ??
        vm.pendingMidiLearnAction?.displayName ??
        'Control';
    return Container(
      key: const Key('midi_learn_active_banner'),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.primaryAccent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.primaryAccent),
      ),
      child: Row(
        children: [
          StudioIcon(
            StudioIconId.uiAutomations,
            color: palette.primaryAccent,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'MIDI Learn activo para [$targetName]: mueve un fader, knob, jog o presiona un pad...',
              style: TextStyle(color: palette.textColor, fontSize: 12),
            ),
          ),
          TextButton(
            key: const Key('cancel_midi_learn_btn'),
            onPressed: vm.cancelMidiLearn,
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChips(
    List<String> categories,
    TunnerThemePalette palette,
  ) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: categories.map((cat) {
          final isSelected = _selectedCategory == cat;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(
                cat,
                style: TextStyle(
                  fontSize: 12,
                  color: isSelected ? Colors.black : palette.textColor,
                ),
              ),
              selected: isSelected,
              selectedColor: palette.primaryAccent,
              backgroundColor: palette.cardBackground,
              onSelected: (val) {
                if (val) setState(() => _selectedCategory = cat);
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildContinuousList(
    DjConsoleViewModel vm,
    DjMidiProfileEntity profile,
    TunnerThemePalette palette,
  ) {
    final params = DjMidiContinuousParam.values;
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: params.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final param = params[index];
        final bindings = profile.findBindingsForContinuousParam(param);
        final isLearningThis = vm.pendingMidiLearnParam == param;
        return _buildMappingRow(
          title: param.displayName,
          subtitle: param.isJogWheel ? 'Jog / Encoder' : 'Fader / Knob',
          bindings: bindings,
          isLearning: isLearningThis,
          palette: palette,
          learnKey: Key('midi_learn_param_${param.name}'),
          onLearn: () => vm.startMidiLearnContinuous(param),
          onUnbind: (controlKey) =>
              vm.unbindMidiControl(controlKey, param: param),
        );
      },
    );
  }

  Widget _buildDiscreteList(
    DjConsoleViewModel vm,
    DjMidiProfileEntity profile,
    TunnerThemePalette palette,
  ) {
    final actions = DjAction.values
        .where((a) => a.category == _selectedCategory)
        .toList();
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: actions.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final action = actions[index];
        final bindings = profile.findBindingsForAction(action);
        final isLearningThis = vm.pendingMidiLearnAction == action;
        return _buildMappingRow(
          title: action.displayName,
          subtitle: action.category,
          bindings: bindings,
          isLearning: isLearningThis,
          palette: palette,
          learnKey: Key('midi_learn_action_${action.name}'),
          onLearn: () => vm.startMidiLearnAction(action),
          onUnbind: (controlKey) =>
              vm.unbindMidiControl(controlKey, action: action),
        );
      },
    );
  }

  Widget _buildMappingRow({
    required String title,
    required String subtitle,
    required List<DjMidiBinding> bindings,
    required bool isLearning,
    required TunnerThemePalette palette,
    required Key learnKey,
    required VoidCallback onLearn,
    required void Function(String controlKey) onUnbind,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: palette.cardBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isLearning
              ? palette.primaryAccent
              : palette.staffLinesColor.withValues(alpha: 0.18),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: palette.textColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(color: palette.textMutedColor, fontSize: 11),
                ),
              ],
            ),
          ),
          if (bindings.isNotEmpty)
            Wrap(
              spacing: 6,
              children: bindings.map((b) {
                return Chip(
                  label: Text(
                    b.controlKey,
                    style: const TextStyle(fontSize: 11),
                  ),
                  deleteIcon: StudioIcon(
                    StudioIconId.uiCloseConfirm,
                    size: 14,
                    color: palette.primaryAccent,
                  ),
                  onDeleted: () => onUnbind(b.controlKey),
                  backgroundColor: palette.scaffoldBackground,
                  labelStyle: TextStyle(color: palette.primaryAccent),
                );
              }).toList(),
            ),
          const SizedBox(width: 8),
          ElevatedButton(
            key: learnKey,
            onPressed: onLearn,
            style: ElevatedButton.styleFrom(
              backgroundColor: isLearning
                  ? Colors.amber
                  : palette.primaryAccent,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 32),
            ),
            child: Text(
              isLearning ? 'Escuchando...' : 'MIDI Learn',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _promptSaveProfile(
    BuildContext context,
    DjConsoleViewModel vm,
    TunnerThemePalette palette,
  ) async {
    final controller = TextEditingController(
      text: '${vm.midiProfile.name} Custom',
    );
    final result = await showDialog<String>(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          backgroundColor: palette.cardBackground,
          title: Text(
            'Guardar Perfil MIDI',
            style: TextStyle(color: palette.textColor),
          ),
          content: TextField(
            controller: controller,
            style: TextStyle(color: palette.textColor),
            decoration: const InputDecoration(hintText: 'Nombre del perfil'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogCtx).pop(controller.text),
              child: const Text('Guardar'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (result != null && result.trim().isNotEmpty) {
      await vm.saveMidiProfileAs(result.trim());
    }
  }
}
