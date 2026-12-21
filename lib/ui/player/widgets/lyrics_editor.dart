import 'package:material_ui/material_ui.dart';
import 'package:tunomize/domain/lyrics.dart';

class LyricsEditor extends StatefulWidget {
  const LyricsEditor(this.source, {super.key});
  final String source;
  @override
  State<LyricsEditor> createState() => _LyricsEditorState();
}

class _LyricsEditorState extends State<LyricsEditor> {
  late final input = TextEditingController(text: widget.source);
  String? error;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void apply() {
    try {
      Navigator.pop(context, LyricsDocument(input.text));
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit synced lyrics'),
    scrollable: true,
    content: SizedBox(
      width: 560,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Edit timestamps and lyrics, then preview your changes. Use Save LRC in the player to keep them.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: input,
            autocorrect: false,
            enableSuggestions: false,
            minLines: 5,
            maxLines: 14,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              hintText: '[00:12.50]First line',
              errorText: error,
              errorMaxLines: 3,
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: apply, child: const Text('Preview')),
    ],
  );
}
