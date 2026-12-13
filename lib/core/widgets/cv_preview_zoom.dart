import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Wheel scrolling remains scrolling; desktop zoom requires the Control key.
class CvPreviewZoom extends StatefulWidget {
  const CvPreviewZoom({super.key, required this.child});
  final Widget child;

  @override
  State<CvPreviewZoom> createState() => _CvPreviewZoomState();
}

class _CvPreviewZoomState extends State<CvPreviewZoom> {
  bool _control = HardwareKeyboard.instance.isControlPressed;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_keyChanged);
  }

  bool _keyChanged(KeyEvent event) {
    final pressed = HardwareKeyboard.instance.isControlPressed;
    if (pressed != _control) setState(() => _control = pressed);
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_keyChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final touchPlatform = {
      TargetPlatform.android,
      TargetPlatform.iOS,
    }.contains(defaultTargetPlatform);
    return Listener(
      onPointerSignal: (event) {
        if (_control && event is PointerScrollEvent) {
          // Claim Ctrl+wheel so the surrounding scroll view stays still.
          GestureBinding.instance.pointerSignalResolver.register(event, (_) {});
        }
      },
      child: InteractiveViewer(
        minScale: 1,
        maxScale: 4,
        scaleEnabled: touchPlatform || _control,
        child: widget.child,
      ),
    );
  }
}
