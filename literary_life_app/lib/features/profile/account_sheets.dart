import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/sheet.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_page.dart';

Future<void> showProfileSheet(BuildContext context) =>
    showAppSheet<void>(context, builder: (_) => const _ProfileSheet());

Future<void> showPasswordSheet(BuildContext context) =>
    showAppSheet<void>(context, builder: (_) => const _PasswordSheet());

Future<void> showDeleteAccountSheet(BuildContext context) =>
    showAppSheet<void>(context, builder: (_) => const _DeleteAccountSheet());

/// 三個帳號表單共用的送出流程與版面。
class _AccountForm extends StatefulWidget {
  const _AccountForm({
    required this.title,
    required this.submitLabel,
    required this.onSubmit,
    required this.fields,
    this.doneMessage,
    this.intro,
  });

  final String title;
  final String submitLabel;
  final String? intro;
  final String? doneMessage;
  final Future<void> Function() onSubmit;
  final List<Widget> fields;

  @override
  State<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<_AccountForm> {
  final _formKey = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit();
      if (!mounted) return;
      final host = Navigator.of(context).context;
      Navigator.pop(context);
      final message = widget.doneMessage;
      if (message != null && host.mounted) host.notify(message);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = ApiException.describe(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: widget.title,
    footer: SubmitButton(label: widget.submitLabel, busy: _busy, onPressed: _submit),
    child: Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: Space.x2),
          FormError(_error),
          if (widget.intro != null) ...[
            Text(widget.intro!, style: context.type.bodyMuted),
            const SizedBox(height: Space.x5),
          ],
          for (final (index, field) in widget.fields.indexed) ...[
            if (index > 0) const SizedBox(height: Space.x4),
            field,
          ],
        ],
      ),
    ),
  );
}

class _ProfileSheet extends StatefulWidget {
  const _ProfileSheet();

  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<_ProfileSheet> {
  late final _nickname = TextEditingController(text: context.read<AuthController>().user?.nickname);
  late final _bio = TextEditingController(text: context.read<AuthController>().user?.bio);

  @override
  void dispose() {
    _nickname.dispose();
    _bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AccountForm(
    title: '編輯個人資料',
    submitLabel: '儲存',
    doneMessage: '個人資料已更新',
    onSubmit: () => context.read<AuthController>().updateProfile(
      nickname: _nickname.text.trim(),
      bio: _bio.text.trim(),
    ),
    fields: [
      TextFormField(
        controller: _nickname,
        maxLength: 50,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(labelText: '暱稱', counterText: ''),
        validator: (value) => (value ?? '').trim().isEmpty ? '請輸入暱稱' : null,
      ),
      TextFormField(
        controller: _bio,
        minLines: 3,
        maxLines: 6,
        maxLength: 500,
        decoration: const InputDecoration(labelText: '自我介紹', counterText: ''),
      ),
    ],
  );
}

class _PasswordSheet extends StatefulWidget {
  const _PasswordSheet();

  @override
  State<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends State<_PasswordSheet> {
  final _current = TextEditingController();
  final _replacement = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _replacement.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AccountForm(
    title: '修改密碼',
    submitLabel: '更新密碼',
    doneMessage: '密碼已更新，其他裝置需要重新登入',
    onSubmit: () => context.read<AuthController>().changePassword(_current.text, _replacement.text),
    fields: [
      TextFormField(
        controller: _current,
        obscureText: true,
        autofillHints: const [AutofillHints.password],
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(labelText: '目前的密碼'),
        validator: (value) => (value ?? '').isEmpty ? '請輸入目前的密碼' : null,
      ),
      TextFormField(
        controller: _replacement,
        obscureText: true,
        autofillHints: const [AutofillHints.newPassword],
        decoration: const InputDecoration(
          labelText: '新密碼',
          helperText: '至少 $minPasswordLength 個字元',
        ),
        validator: validateNewPassword,
      ),
    ],
  );
}

class _DeleteAccountSheet extends StatefulWidget {
  const _DeleteAccountSheet();

  @override
  State<_DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends State<_DeleteAccountSheet> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AccountForm(
    title: '刪除帳號',
    submitLabel: '永久刪除',
    intro: '你的作品、靈感、回應與好友關係都會立刻刪除，無法復原。你建立的群組會移交給最早加入的成員。',
    onSubmit: () => context.read<AuthController>().deleteAccount(_password.text),
    fields: [
      TextFormField(
        controller: _password,
        obscureText: true,
        decoration: const InputDecoration(labelText: '輸入密碼確認'),
        validator: (value) => (value ?? '').isEmpty ? '請輸入密碼' : null,
      ),
    ],
  );
}
