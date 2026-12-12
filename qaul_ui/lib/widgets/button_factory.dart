part of 'widgets.dart';

class QaulButton extends StatelessWidget {
  const QaulButton({
    super.key,
    required this.label,
    this.style,
    this.onPressed,
    this.backgroundColor,
  });

  final String label;
  final TextStyle? style;
  final VoidCallback? onPressed;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed ?? () {},
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.all(
          backgroundColor ?? Colors.transparent,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10.0),
        child: Text(label, style: style ?? const TextStyle(fontSize: 16)),
      ),
    );
  }
}
