import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:wild/l10n/app_strings.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/platform_controls.dart';

enum SourceImportInput { file, link }

Future<SourceImportInput?> chooseSourceImport(
  BuildContext context,
  String title,
) {
  final choices = {
    SourceImportInput.file: context.ui('本地文件'),
    SourceImportInput.link: context.ui('链接导入'),
  };
  if (usesAppleGlass) {
    return showCupertinoModalPopup<SourceImportInput>(
      context: context,
      builder:
          (sheet) => CupertinoActionSheet(
            title: Text(sheet.ui(title)),
            actions: [
              for (final choice in choices.entries)
                CupertinoActionSheetAction(
                  onPressed: () => Navigator.pop(sheet, choice.key),
                  child: Text(choice.value),
                ),
            ],
            cancelButton: CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(sheet),
              child: Text(sheet.ui('取消')),
            ),
          ),
    );
  }
  return showModalBottomSheet<SourceImportInput>(
    context: context,
    showDragHandle: true,
    builder:
        (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                sheet.ui(title),
                style: Theme.of(sheet).textTheme.titleMedium,
              ),
              for (final choice in choices.entries)
                ListTile(
                  leading: Icon(
                    choice.key == SourceImportInput.file
                        ? Icons.file_open_outlined
                        : Icons.link,
                  ),
                  title: Text(choice.value),
                  onTap: () => Navigator.pop(sheet, choice.key),
                ),
            ],
          ),
        ),
  );
}

Future<String?> showSourceInput(
  BuildContext context,
  String title,
  String label, {
  String initial = '',
  bool url = false,
}) => showAdaptiveDialog<String>(
  context: context,
  builder:
      (dialog) => _SourceInputDialog(
        title: dialog.ui(title),
        label: dialog.ui(label),
        initial: initial,
        url: url,
      ),
);

class _SourceInputDialog extends StatefulWidget {
  const _SourceInputDialog({
    required this.title,
    required this.label,
    required this.initial,
    required this.url,
  });

  final String title, label, initial;
  final bool url;

  @override
  State<_SourceInputDialog> createState() => _SourceInputDialogState();
}

class _SourceInputDialogState extends State<_SourceInputDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog.adaptive(
    title: Text(widget.title),
    scrollable: true,
    content: AppTextField(
      controller: _controller,
      autofocus: true,
      autocorrect: !widget.url,
      enableSuggestions: !widget.url,
      keyboardType: widget.url ? TextInputType.url : TextInputType.text,
      textInputAction: TextInputAction.done,
      onSubmitted: (value) => Navigator.pop(context, value),
      maxLines: 1,
      decoration: InputDecoration(labelText: widget.label),
    ),
    actions: [
      AppButton.text(
        onPressed: () => Navigator.pop(context),
        child: Text(context.ui('取消')),
      ),
      AppButton.filled(
        onPressed: () => Navigator.pop(context, _controller.text),
        child: Text(context.ui('确定')),
      ),
    ],
  );
}
