import 'package:flutter/material.dart';

class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});
  final Widget child;

  static const ImageProvider _cachedBgImage = ResizeImage(
    AssetImage('assets/images/bg.jpg'),
    width: 640,
  );

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              image: DecorationImage(
                image: _cachedBgImage,
                fit: BoxFit.cover,
              ),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFD9A06B), Color(0xFFB8733F), Color(0xFF8A4B2A)],
              ),
            ),
            child: ColoredBox(
              color: Color(0x7A8A4A1E),
            ),
          ),
        ),
        SafeArea(child: child),
      ],
    );
  }
}
