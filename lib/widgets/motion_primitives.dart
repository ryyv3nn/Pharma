// motion_primitives.dart — Primitif animasi ringan
// Stagger entrance, umpan balik tekan taktil, dan transisi antar-konten dengan guard reduced-motion.
import 'package:flutter/material.dart';

// Menampilkan anak dengan fade dan geser naik halus sekali saat muncul.
// Jika pengguna mengaktifkan reduced-motion di sistem, anak langsung tampil statis.
class StaggerReveal extends StatefulWidget {
  final Widget child;
  final int delayMs;
  final Duration duration;
  final double offsetY;

  const StaggerReveal({
    super.key,
    required this.child,
    this.delayMs = 0,
    this.duration = const Duration(milliseconds: 300),
    this.offsetY = 10.0,
  });

  @override
  State<StaggerReveal> createState() => _StaggerRevealState();
}

class _StaggerRevealState extends State<StaggerReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _opacity = curved;
    _slide = Tween<Offset>(
      begin: Offset(0, widget.offsetY),
      end: Offset.zero,
    ).animate(curved);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1.0;
      return;
    }
    final cappedDelay = widget.delayMs.clamp(0, 240);
    if (cappedDelay == 0) {
      _controller.forward();
    } else {
      Future<void>.delayed(Duration(milliseconds: cappedDelay), () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _opacity.value,
        child: Transform.translate(
          offset: _slide.value,
          child: child,
        ),
      ),
    );
  }
}

// Memberi efek tekan fisik halus (scale 0.97) tanpa mengganggu InkWell di dalamnya.
// Menggunakan Listener agar event tap dan ripple Material tetap berjalan normal.
class TactilePress extends StatefulWidget {
  final Widget child;
  final double pressedScale;

  const TactilePress({
    super.key,
    required this.child,
    this.pressedScale = 0.97,
  });

  @override
  State<TactilePress> createState() => _TactilePressState();
}

class _TactilePressState extends State<TactilePress> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: reduce ? null : (_) => _setPressed(true),
      onPointerUp: reduce ? null : (_) => _setPressed(false),
      onPointerCancel: reduce ? null : (_) => _setPressed(false),
      child: AnimatedScale(
        scale: (!reduce && _pressed) ? widget.pressedScale : 1.0,
        duration: reduce ? Duration.zero : const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

// Transisi halus saat mengganti tampilan zona atau tab konten.
// Otomatis memendek ke durasi nol bila sistem meminta reduced-motion.
class MotionSwitcher extends StatelessWidget {
  final Widget child;
  final Duration duration;

  const MotionSwitcher({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 220),
  });

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: reduce ? Duration.zero : duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.topCenter,
        children: [
          ...previousChildren,
          ?currentChild,
        ],
      ),
      transitionBuilder: (child, animation) {
        if (reduce) return child;
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.025),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: slide, child: child),
        );
      },
      child: child,
    );
  }
}
