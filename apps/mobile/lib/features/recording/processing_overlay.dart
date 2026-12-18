import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../core/theme/svaram_theme.dart';

class ProcessingOverlay extends StatelessWidget {
  const ProcessingOverlay(
      {super.key, required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !active,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: active,
            child: ExcludeSemantics(
              excluding: active,
              child: AbsorbPointer(
                absorbing: active,
                child: ImageFiltered(
                  enabled: active,
                  imageFilter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                  child: child,
                ),
              ),
            ),
          ),
          if (active)
            ColoredBox(
              color: Color(0x55ffffff),
              child: Center(
                child: Semantics(
                  liveRegion: true,
                  label: 'Transcribing audio',
                  child: const CircularProgressIndicator(
                    color: SvaramTheme.primaryBlue,
                    strokeWidth: 3,
                    strokeCap: StrokeCap.round,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
