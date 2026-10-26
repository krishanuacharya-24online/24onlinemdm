import 'package:flutter/material.dart';

const verifyBlue = Color(0xff255adb);
ThemeData verifyTheme() => ThemeData(
  useMaterial3: true,
  brightness: Brightness.light,
  colorScheme: ColorScheme.fromSeed(
    seedColor: verifyBlue,
    surface: Colors.white,
  ).copyWith(primary: verifyBlue),
  scaffoldBackgroundColor: const Color(0xfff6f8fc),
  textTheme: ThemeData.light().textTheme.apply(
    bodyColor: const Color(0xff142340),
    displayColor: const Color(0xff142340),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
  ),
  cardTheme: const CardThemeData(
    elevation: 0,
    color: Colors.white,
    margin: EdgeInsets.symmetric(vertical: 10),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(20)),
    ),
  ),
);

class VerifyCard extends StatelessWidget {
  final Widget child;
  const VerifyCard({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(padding: const EdgeInsets.all(24), child: child),
  );
}

class PrimaryAction extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const PrimaryAction(this.label, this.onPressed, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20),
    child: FilledButton(
      onPressed: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(label, textAlign: TextAlign.center),
      ),
    ),
  );
}
