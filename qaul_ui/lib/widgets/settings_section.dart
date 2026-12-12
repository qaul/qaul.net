part of 'widgets.dart';

class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    required this.name,
    required this.icon,
    required this.content,
    this.contentEndOverhang = 0,
  });

  final String name;
  final Widget icon;
  final Widget content;

  /// How far [content] reaches past the section's end edge, for rows that
  /// end in a control whose visible edge is inside its box (a switch's
  /// track): lay the section out that much wider and the header is padded
  /// back.
  final double contentEndOverhang;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsetsDirectional.only(end: contentEndOverhang),
          child: Row(
            children: [
              icon,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                child: Text(name),
              ),
              const Expanded(child: Divider()),
            ],
          ),
        ),
        const SizedBox(height: 12),
        content,
      ],
    );
  }
}
