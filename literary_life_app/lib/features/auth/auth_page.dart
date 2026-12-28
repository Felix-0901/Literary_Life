import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/frame.dart';
import '../../core/widgets/vertical_verse.dart';
import 'auth_controller.dart';

const minPasswordLength = 8;

String? validateNewPassword(String? value) =>
    (value ?? '').length < minPasswordLength ? '密碼至少 $minPasswordLength 個字元' : null;

/// 登入與註冊共用一頁，切換時保留已輸入的 email 與密碼。
class AuthPage extends StatelessWidget {
  const AuthPage({super.key});

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= Breakpoints.wide;
    const form = SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: Space.x6, vertical: Space.x8),
          child: SizedBox(width: Measure.form, child: _AuthForm()),
        ),
      ),
    );
    return Scaffold(
      body: wide
          ? const Row(
              children: [
                Expanded(child: _Cover()),
                Expanded(child: form),
              ],
            )
          : form,
    );
  }
}

/// 寬螢幕左側的書封。
class _Cover extends StatelessWidget {
  const _Cover();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.colors.panel,
    child: Padding(
      padding: const EdgeInsets.all(Space.x12),
      child: Center(
        child: VerticalVerse(
          '把生活拾起，寫成文字。',
          style: context.type.display.copyWith(color: context.colors.onPanel, fontSize: 40),
        ),
      ),
    ),
  );
}

class _AuthForm extends StatefulWidget {
  const _AuthForm();

  @override
  State<_AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<_AuthForm> {
  final _formKey = GlobalKey<FormState>();
  final _nickname = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _registering = false;
  bool _showPassword = false;
  bool _busy = false;
  late String? _message = context.read<AuthController>().notice;

  @override
  void dispose() {
    _nickname.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    final auth = context.read<AuthController>();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final email = _email.text.trim();
      if (_registering) {
        await auth.register(_nickname.text.trim(), email, _password.text);
      } else {
        await auth.login(email, _password.text);
      }
    } catch (error) {
      if (mounted) setState(() => _message = ApiException.describe(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _switchMode() {
    _formKey.currentState!.reset();
    setState(() {
      _registering = !_registering;
      _message = null;
    });
  }

  @override
  Widget build(BuildContext context) => AutofillGroup(
    child: Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(child: Seal('拾', size: 64, filled: true)),
          const SizedBox(height: Space.x5),
          Text('拾字日常', style: context.type.display, textAlign: TextAlign.center),
          const SizedBox(height: Space.x1),
          Text(
            _registering ? '建立帳號，開始記錄' : '把生活拾起，寫成文字',
            style: context.type.bodyMuted,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Space.x8),
          FormError(_message),
          AnimatedSize(
            duration: Motion.standard,
            curve: Motion.curve,
            alignment: Alignment.topCenter,
            child: _registering
                ? Padding(
                    padding: const EdgeInsets.only(bottom: Space.x4),
                    child: TextFormField(
                      controller: _nickname,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.nickname],
                      decoration: const InputDecoration(labelText: '暱稱'),
                      validator: (value) => (value ?? '').trim().isEmpty ? '請輸入暱稱' : null,
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            decoration: const InputDecoration(labelText: '電子郵件'),
            validator: (value) =>
                RegExp(r'^\S+@\S+\.\S+$').hasMatch((value ?? '').trim()) ? null : '請輸入有效的電子郵件',
          ),
          const SizedBox(height: Space.x4),
          TextFormField(
            controller: _password,
            obscureText: !_showPassword,
            textInputAction: TextInputAction.done,
            autofillHints: [_registering ? AutofillHints.newPassword : AutofillHints.password],
            onFieldSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: '密碼',
              helperText: _registering ? '至少 $minPasswordLength 個字元' : null,
              suffixIcon: IconButton(
                onPressed: () => setState(() => _showPassword = !_showPassword),
                tooltip: _showPassword ? '隱藏密碼' : '顯示密碼',
                icon: Icon(
                  _showPassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                ),
              ),
            ),
            // 舊帳號的密碼可能較短，登入時只檢查有沒有輸入。
            validator: (value) => _registering
                ? validateNewPassword(value)
                : ((value ?? '').isEmpty ? '請輸入密碼' : null),
          ),
          const SizedBox(height: Space.x6),
          SubmitButton(label: _registering ? '註冊' : '登入', busy: _busy, onPressed: _submit),
          const SizedBox(height: Space.x2),
          TextButton(
            onPressed: _busy ? null : _switchMode,
            child: Text(_registering ? '已經有帳號？登入' : '還沒有帳號？註冊'),
          ),
        ],
      ),
    ),
  );
}
