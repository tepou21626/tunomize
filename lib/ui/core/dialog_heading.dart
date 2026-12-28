import 'package:material_ui/material_ui.dart';

class DialogHeading extends StatelessWidget {
  const DialogHeading(this.title, {super.key, this.enabled = true});

  final Widget title;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: title),
      IconButton(
        tooltip: 'Close',
        icon: const Icon(Icons.close_rounded),
        onPressed: enabled ? () => Navigator.pop(context) : null,
      ),
    ],
  );
}
