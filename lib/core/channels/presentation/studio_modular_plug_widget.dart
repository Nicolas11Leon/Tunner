import 'dart:async';

import 'package:flutter/material.dart';
import '../../design_system/atoms/studio_listenable_builder.dart';
import '../../design_system/studio_theme_provider.dart';
import '../domain/i_studio_patchbay_routing_service.dart';
import '../domain/studio_modular_plug.dart';
import 'studio_channel_modals.dart';

/// Widget visual que simula un Jack/Plug modular tipo hardware interactivo.
/// Permite conectar o desconectar herramientas a canales nombrables de estudio
/// y sincronizar bidireccionalmente los parámetros de audio y reproducción.
class StudioModularPlugWidget extends StatelessWidget {
  final StudioModularPlug plug;
  final IStudioPatchbayRoutingService routingService;
  final double size;
  final bool showLabel;

  const StudioModularPlugWidget({
    super.key,
    required this.plug,
    required this.routingService,
    this.size = 28.0,
    this.showLabel = true,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);

    return StudioListenableBuilder(
      listenable: routingService,
      builder: (context, _) {
        final currentPlug = routingService.plugs[plug.id] ?? plug;
        final colorHex = routingService.getColorForPlug(currentPlug);
        final plugColor = Color(colorHex);
        final isPulsing = routingService.activePulsePlugId == currentPlug.id;
        final connectedBus = currentPlug.connectedChannelId != null
            ? routingService.matrix.channels[currentPlug.connectedChannelId!]
            : null;

        final tooltipText = currentPlug.isConnected
            ? '${currentPlug.label} -> Conectado a ${connectedBus?.name ?? currentPlug.connectedChannelId} (${connectedBus?.activeBpm.toStringAsFixed(1) ?? '120'} BPM • ${connectedBus?.activeCamelotKey ?? '8B'})'
            : '${currentPlug.label} (Clic para conectar a un canal)';

        return Tooltip(
          message: tooltipText,
          child: InkWell(
            onTap: () => _showChannelSelectorMenu(context, currentPlug),
            borderRadius: BorderRadius.circular(size),
            child: Padding(
              padding: const EdgeInsets.all(4.0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Conector Jack Circular Vectorial
                  Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tokens.inputSurface,
                      border: Border.all(
                        color: isPulsing ? tokens.textPrimary : plugColor,
                        width: isPulsing ? 2.5 : 1.8,
                      ),
                      boxShadow: currentPlug.isConnected
                          ? [
                              BoxShadow(
                                color:
                                    (isPulsing ? tokens.textPrimary : plugColor)
                                        .withValues(
                                          alpha: isPulsing ? 0.9 : 0.45,
                                        ),
                                blurRadius: isPulsing ? 12 : 6,
                                spreadRadius: isPulsing ? 2 : 0,
                              ),
                            ]
                          : null,
                    ),
                    child: Center(
                      child: Container(
                        width: size * 0.45,
                        height: size * 0.45,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tokens.canvasBackground,
                          border: Border.all(
                            color: tokens.borderHairline,
                            width: 1.0,
                          ),
                        ),
                        child: Center(
                          child: Container(
                            width: size * 0.2,
                            height: size * 0.2,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: currentPlug.isConnected
                                  ? plugColor
                                  : tokens.textMuted.withValues(alpha: 0.3),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  if (showLabel) ...[
                    const SizedBox(width: 6),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          currentPlug.label,
                          style: TextStyle(
                            color: currentPlug.isConnected
                                ? tokens.textPrimary
                                : tokens.textSecondary,
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.3,
                          ),
                        ),
                        Text(
                          currentPlug.isConnected
                              ? (connectedBus?.shortCode ??
                                    currentPlug.connectedChannelId!
                                        .replaceAll('_', ' ')
                                        .toUpperCase())
                              : 'DESCONECTADO',
                          style: TextStyle(
                            color: currentPlug.isConnected
                                ? plugColor
                                : tokens.textMuted,
                            fontSize: 8.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showChannelSelectorMenu(
    BuildContext context,
    StudioModularPlug targetPlug,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);

    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: tokens.panelBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(tokens.borderRadiusLarge),
          ),
        ),
        builder: (ctx) {
          return StudioListenableBuilder(
            listenable: routingService,
            builder: (ctx, _) {
              final channels = routingService.channels;

              return SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.cable,
                            color: tokens.accentPrimary,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'CONECTAR PLUG: ${targetPlug.label}',
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.add, size: 12),
                            label: const Text(
                              'Crear Canal',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: tokens.accentPrimary.withValues(
                                alpha: 0.15,
                              ),
                              foregroundColor: tokens.accentPrimary,
                              side: BorderSide(
                                color: tokens.accentPrimary,
                                width: 1,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                            ),
                            onPressed: () {
                              unawaited(
                                StudioCreateChannelModal.show(
                                  context,
                                  routingService: routingService,
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            icon: Icon(
                              Icons.close,
                              color: tokens.textMuted,
                              size: 18,
                            ),
                            onPressed: () => Navigator.of(ctx).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Selecciona el canal con el que deseas enlazar esta herramienta (sincroniza BPM, tono y audio en vivo):',
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Lista de Canales Dinámica
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 280),
                        child: SingleChildScrollView(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: channels.map((channel) {
                              final isSelected =
                                  targetPlug.connectedChannelId == channel.id;
                              final chColor = Color(channel.colorHex);

                              return InkWell(
                                onTap: () {
                                  routingService.connectPlugToChannel(
                                    targetPlug.id,
                                    channel.id,
                                  );
                                  Navigator.of(ctx).pop();
                                },
                                borderRadius: BorderRadius.circular(
                                  tokens.borderRadiusSmall,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? chColor.withValues(alpha: 0.22)
                                        : tokens.inputSurface,
                                    borderRadius: BorderRadius.circular(
                                      tokens.borderRadiusSmall,
                                    ),
                                    border: Border.all(
                                      color: isSelected
                                          ? chColor
                                          : tokens.borderHairline,
                                      width: isSelected ? 2.0 : 1.0,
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
                                          color: chColor,
                                          boxShadow: [
                                            BoxShadow(
                                              color: chColor.withValues(
                                                alpha: 0.6,
                                              ),
                                              blurRadius: 4,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            channel.name,
                                            style: TextStyle(
                                              color: isSelected
                                                  ? tokens.textPrimary
                                                  : tokens.textSecondary,
                                              fontSize: 11,
                                              fontWeight: isSelected
                                                  ? FontWeight.bold
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                          Text(
                                            '${channel.shortCode} • ${channel.activeBpm.toStringAsFixed(1)} BPM • ${channel.activeCamelotKey}',
                                            style: TextStyle(
                                              color: isSelected
                                                  ? chColor
                                                  : tokens.textMuted,
                                              fontSize: 9,
                                              fontFamily: 'monospace',
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (channel.isPlaying) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: tokens.statusSuccess
                                                .withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(
                                              3,
                                            ),
                                            border: Border.all(
                                              color: tokens.statusSuccess,
                                              width: 0.8,
                                            ),
                                          ),
                                          child: Text(
                                            'PLAY',
                                            style: TextStyle(
                                              color: tokens.statusSuccess,
                                              fontSize: 7.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),

                      const SizedBox(height: 14),
                      // Botón Desconectar Plug
                      OutlinedButton.icon(
                        icon: Icon(
                          Icons.power_off,
                          size: 14,
                          color: tokens.statusError,
                        ),
                        label: Text(
                          'Desconectar Plug (Suspender Recepción de Parámetros)',
                          style: TextStyle(
                            fontSize: 11,
                            color: tokens.statusError,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: tokens.statusError),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                        ),
                        onPressed: () {
                          routingService.disconnectPlug(targetPlug.id);
                          Navigator.of(ctx).pop();
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
