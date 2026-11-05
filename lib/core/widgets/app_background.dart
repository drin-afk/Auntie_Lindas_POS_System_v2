import 'package:flutter/material.dart';

class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        image: DecorationImage(
          image: AssetImage('assets/images/bg.jpg'),
          fit: BoxFit.cover,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD9A06B), Color(0xFFB8733F), Color(0xFF8A4B2A)],
        ),
      ),
      child: Container(
        color: const Color(0xFF8A4A1E).withValues(alpha: 0.48),
        child: SafeArea(child: child),
      ),
    );
  }
}
