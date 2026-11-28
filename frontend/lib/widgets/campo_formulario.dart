import 'package:flutter/material.dart';

class CampoFormulario extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icono;
  final String? hint;
  final int maxLines;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final Widget? suffixIcon;
  final bool enabled;

  const CampoFormulario({
    super.key,
    required this.controller,
    required this.label,
    required this.icono,
    this.hint,
    this.maxLines = 1,
    this.keyboardType,
    this.validator,
    this.suffixIcon,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final alertaColor = isDark ? const Color(0xFFFF7A7A) : scheme.error;
    final rellenoColor = isDark
        ? const Color(0xFF232C25)
        : scheme.surfaceContainerLowest;
    final bordeNormal = isDark
        ? const Color(0xFF3C4B40)
        : scheme.outlineVariant;

    return TextFormField(
      controller: controller,
      enabled: enabled,
      maxLines: maxLines,
      keyboardType: keyboardType,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: rellenoColor,
        prefixIcon: Icon(icono, color: scheme.primary),
        suffixIcon: suffixIcon,
        labelStyle: TextStyle(
          color: isDark ? const Color(0xFFC7D4CA) : scheme.onSurfaceVariant,
        ),
        hintStyle: TextStyle(
          color: isDark ? const Color(0xFF8A9B8F) : scheme.onSurfaceVariant,
        ),
        errorStyle: TextStyle(
          color: alertaColor,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: bordeNormal),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: alertaColor, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: alertaColor, width: 2),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}