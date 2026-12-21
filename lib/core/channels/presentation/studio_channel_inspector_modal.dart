import 'package:flutter/material.dart';
import '../../design_system/atoms/studio_listenable_builder.dart';
import '../../design_system/studio_design_system.dart';
import '../domain/i_studio_patchbay_routing_service.dart';
import '../domain/studio_channel_bus.dart';
import '../domain/studio_modular_plug.dart';

/// Alias de compatibilidad hacia atrás para invocaciones previas de
/// [StudioChannelInspectorModal].
typedef StudioRenameChannelModal = StudioChannelInspectorModal;

/// Abre el inspector reactivo de canal para ajustar ganancia, estado de mute,
/// transporte, conexiones patchbay y nombre en línea.
Future<void> showStudioChannelInspectorModal(
  BuildContext context, {
  required IStudioPatchbayRoutingService routingService,
  required StudioChannelBus channel,
}) {
  return StudioChannelInspectorModal.show(
    context,
    routingService: routingService,
    channel: channel,
  );
}

/// Alias de compatibilidad hacia atrás para [showStudioChannelInspectorModal].
Future<void> showStudioRenameChannelModal(
  BuildContext context, {
  required IStudioPatchbayRoutingService routingService,
  required StudioChannelBus channel,
}) {
  return StudioChannelInspectorModal.show(
    context,
    routingService: routingService,
    channel: channel,
  );
}

/// Inspector reactivo en tiempo real para un bus de canal del Patchbay.
///
/// Todas las mutaciones de ganancia, mute, transporte y ruteo de plugs se
/// aplican en vivo sobre [routingService], por lo que el modal expone cierre
/// explícito (`Cerrar`) sin contratos engañosos de cancelación global y ofrece
/// edición de nombre mediante alternancia explícita en línea.
class StudioChannelInspectorModal extends StatefulWidget {
  final IStudioPatchbayRoutingService routingService;
  final StudioChannelBus channel;

  const StudioChannelInspectorModal({
    super.key,
    required this.routingService,
    required this.channel,
  });

  static Future<void> show(
    BuildContext context, {
    required IStudioPatchbayRoutingService routingService,
    required StudioChannelBus channel,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => StudioChannelInspectorModal(
        routingService: routingService,
        channel: channel,
      ),
    );
  }

  @override
  State<StudioChannelInspectorModal> createState() =>
      _StudioChannelInspectorModalState();
}

class _StudioChannelInspectorModalState
    extends State<StudioChannelInspectorModal> {
  late final TextEditingController _nameController;
  late final FocusNode _nameFocusNode;
  bool _isEditingName = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.channel.name);
    _nameFocusNode = FocusNode();
  }

  @override
  void dispose() {
    _nameFocusNode.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _startEditingName(String currentName) {
    setState(() {
      _nameController.text = currentName;
      _nameController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: currentName.length,
      );
      _isEditingName = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isEditingName) {
        _nameFocusNode.requestFocus();
      }
    });
  }

  void _saveName(String channelId, String fallbackName) {
    final newName = _nameController.text.trim();
    if (newName.isNotEmpty) {
      widget.routingService.renameChannel(channelId, newName);
    } else {
      _nameController.text = fallbackName;
    }
    _nameFocusNode.unfocus();
    setState(() => _isEditingName = false);
  }

  void _discardNameEdit(String currentName) {
    _nameFocusNode.unfocus();
    setState(() {
      _nameController.text = currentName;
      _isEditingName = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return StudioListenableBuilder(
      listenable: widget.routingService,
      builder: (context, _) {
        final tokens = StudioThemeScope.tokensOf(context);
        final liveChannel = widget.routingService.channels.firstWhere(
          (c) => c.id == widget.channel.id,
          orElse: () => widget.channel,
        );
        final chColor = Color(liveChannel.colorHex);
        final allPlugs = widget.routingService.plugs.values.toList();
        final connectedSources = widget.routingService.matrix
            .findSourcesForChannel(liveChannel.id);
        final connectedSinks = widget.routingService.matrix.findSinksForChannel(
          liveChannel.id,
        );

        return Dialog(
          backgroundColor: tokens.panelBackground,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.borderRadiusLarge),
            side: BorderSide(
              color: tokens.borderHairline,
              width: tokens.borderWidth,
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(context, tokens, liveChannel, chColor),
                  const SizedBox(height: 14),
                  _buildNameSection(tokens, liveChannel, chColor),
                  const SizedBox(height: 14),
                  _buildMixerAndRoutingCard(
                    tokens,
                    liveChannel,
                    chColor,
                    allPlugs,
                    connectedSources,
                    connectedSinks,
                  ),
                  const SizedBox(height: 16),
                  _buildFooter(context, tokens),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context,
    StudioDesignTokens tokens,
    StudioChannelBus liveChannel,
    Color chColor,
  ) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: chColor.withValues(alpha: 0.18),
            border: Border.all(color: chColor, width: 1.5),
          ),
          child: Center(
            child: StudioIcon(
              StudioIconId.modulePatchbay,
              color: chColor,
              size: 14,
              tintCustomAsset: true,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Inspector de Canal',
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.4,
                ),
              ),
              Text(
                'Mezcla, Fader y Matriz de Ruteo (${liveChannel.shortCode})',
                style: TextStyle(color: tokens.textMuted, fontSize: 10),
              ),
            ],
          ),
        ),
        IconButton(
          key: const Key('channel_inspector_header_close_btn'),
          tooltip: 'Cerrar',
          icon: StudioIcon(
            StudioIconId.uiCloseConfirm,
            color: tokens.textMuted,
            size: 16,
            tintCustomAsset: true,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  Widget _buildNameSection(
    StudioDesignTokens tokens,
    StudioChannelBus liveChannel,
    Color chColor,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.inputSurface,
        borderRadius: BorderRadius.circular(tokens.radiusMedium),
        border: Border.all(color: tokens.borderHairline),
      ),
      child: _isEditingName
          ? _buildInlineNameEditor(tokens, liveChannel)
          : _buildChannelIdentitySummary(tokens, liveChannel, chColor),
    );
  }

  Widget _buildChannelIdentitySummary(
    StudioDesignTokens tokens,
    StudioChannelBus liveChannel,
    Color chColor,
  ) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: chColor),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                liveChannel.name,
                key: const Key('channel_inspector_name_text'),
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${liveChannel.shortCode} • ${liveChannel.activeBpm.toStringAsFixed(1)} BPM • ${liveChannel.activeCamelotKey}',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 10,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          key: const Key('channel_inspector_edit_name_btn'),
          icon: StudioIcon(
            StudioIconId.moduleScoreEditor,
            color: tokens.textSecondary,
            size: 12,
            tintCustomAsset: true,
          ),
          label: Text(
            'Renombrar',
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: tokens.borderHairline),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: () => _startEditingName(liveChannel.name),
        ),
      ],
    );
  }

  Widget _buildInlineNameEditor(
    StudioDesignTokens tokens,
    StudioChannelBus liveChannel,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          key: const Key('channel_inspector_name_field'),
          controller: _nameController,
          focusNode: _nameFocusNode,
          autofocus: false,
          style: TextStyle(color: tokens.textPrimary, fontSize: 13),
          decoration: InputDecoration(
            labelText: 'Nombre del canal',
            labelStyle: TextStyle(color: tokens.textSecondary, fontSize: 12),
            filled: true,
            fillColor: tokens.elevatedSurface,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(tokens.radiusMedium),
              borderSide: BorderSide(color: tokens.borderHairline),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(tokens.radiusMedium),
              borderSide: BorderSide(color: tokens.borderHairline),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(tokens.radiusMedium),
              borderSide: BorderSide(color: tokens.borderFocus, width: 1.2),
            ),
          ),
          onSubmitted: (_) => _saveName(liveChannel.id, liveChannel.name),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              key: const Key('channel_inspector_cancel_name_btn'),
              onPressed: () => _discardNameEdit(liveChannel.name),
              child: Text(
                'Descartar',
                style: TextStyle(color: tokens.textSecondary, fontSize: 11.5),
              ),
            ),
            const SizedBox(width: 6),
            ElevatedButton(
              key: const Key('channel_inspector_save_name_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: tokens.accentPrimary,
                foregroundColor: tokens.textOnAccent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                minimumSize: Size.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusMedium),
                ),
              ),
              onPressed: () => _saveName(liveChannel.id, liveChannel.name),
              child: Text(
                'Guardar',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 11.5,
                  color: tokens.textOnAccent,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMixerAndRoutingCard(
    StudioDesignTokens tokens,
    StudioChannelBus liveChannel,
    Color chColor,
    List<StudioModularPlug> allPlugs,
    List<StudioModularPlug> connectedSources,
    List<StudioModularPlug> connectedSinks,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.inputSurface,
        borderRadius: BorderRadius.circular(tokens.radiusMedium),
        border: Border.all(color: tokens.borderHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                'FADER DE CANAL (${(liveChannel.gain * 100).round()}%)',
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildMuteToggle(tokens, liveChannel),
                  const SizedBox(width: 6),
                  _buildPlayBusToggle(tokens, liveChannel, chColor),
                ],
              ),
            ],
          ),
          Slider(
            key: const Key('channel_inspector_gain_slider'),
            value: liveChannel.gain.clamp(0.0, 2.0),
            min: 0.0,
            max: 2.0,
            divisions: 40,
            activeColor: chColor,
            inactiveColor: tokens.borderHairline,
            onChanged: (val) =>
                widget.routingService.setChannelGain(liveChannel.id, val),
          ),
          if (allPlugs.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'CONEXIONES PATCHBAY EN ESTE CANAL (${connectedSources.length + connectedSinks.length} activas):',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: allPlugs.map((plug) {
                final isConnected =
                    connectedSources.any((p) => p.id == plug.id) ||
                    connectedSinks.any((p) => p.id == plug.id);
                return FilterChip(
                  key: Key('channel_inspector_plug_chip_${plug.id}'),
                  label: Text(
                    plug.label,
                    style: TextStyle(
                      fontSize: 10,
                      color: isConnected
                          ? tokens.textPrimary
                          : tokens.textSecondary,
                    ),
                  ),
                  selected: isConnected,
                  selectedColor: chColor.withValues(alpha: 0.25),
                  backgroundColor: tokens.elevatedSurface,
                  checkmarkColor: chColor,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onSelected: (selected) {
                    if (selected) {
                      widget.routingService.connectPlugToChannel(
                        plug.id,
                        liveChannel.id,
                      );
                    } else {
                      widget.routingService.disconnectPlug(plug.id);
                    }
                  },
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMuteToggle(
    StudioDesignTokens tokens,
    StudioChannelBus liveChannel,
  ) {
    return InkWell(
      key: const Key('channel_inspector_mute_btn'),
      onTap: () => widget.routingService.toggleChannelMute(liveChannel.id),
      borderRadius: BorderRadius.circular(tokens.radiusMedium),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: liveChannel.isMuted
              ? tokens.statusError.withValues(alpha: 0.2)
              : tokens.elevatedSurface,
          borderRadius: BorderRadius.circular(tokens.radiusMedium),
          border: Border.all(
            color: liveChannel.isMuted
                ? tokens.statusError
                : tokens.borderHairline,
          ),
        ),
        child: Text(
          liveChannel.isMuted ? 'MUTEADO' : 'ACTIVO',
          style: TextStyle(
            color: liveChannel.isMuted
                ? tokens.statusError
                : tokens.statusSuccess,
            fontSize: 9.5,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildPlayBusToggle(
    StudioDesignTokens tokens,
    StudioChannelBus liveChannel,
    Color chColor,
  ) {
    return InkWell(
      key: const Key('channel_inspector_toggle_play_btn'),
      onTap: () => widget.routingService.publishChannelParameters(
        liveChannel.id,
        isPlaying: !liveChannel.isPlaying,
      ),
      borderRadius: BorderRadius.circular(tokens.radiusMedium),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: liveChannel.isPlaying
              ? chColor.withValues(alpha: 0.2)
              : tokens.elevatedSurface,
          borderRadius: BorderRadius.circular(tokens.radiusMedium),
          border: Border.all(
            color: liveChannel.isPlaying ? chColor : tokens.borderHairline,
          ),
        ),
        child: Text(
          liveChannel.isPlaying ? 'STOP BUS' : 'PLAY BUS',
          style: TextStyle(
            color: liveChannel.isPlaying ? chColor : tokens.textSecondary,
            fontSize: 9.5,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context, StudioDesignTokens tokens) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 8,
        children: [
          ElevatedButton(
            key: const Key('channel_inspector_close_btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: tokens.accentPrimary,
              foregroundColor: tokens.textOnAccent,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(tokens.radiusMedium),
              ),
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              'Cerrar',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: tokens.textOnAccent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
