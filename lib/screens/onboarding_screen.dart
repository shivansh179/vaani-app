import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/copy.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../services/api.dart';

/// Welcome slides → phone → OTP → profile → privacy.
/// Design-review fixes: one progress indicator for the whole setup, profile and
/// "what will you record" merged into one step, consent box starts unticked,
/// Verify stays disabled until all 6 digits are entered, no plan picker before
/// the user has seen any value (everyone starts on Free).
/// Indian mobile numbers: 10 digits starting with 6–9.
bool isValidIndianMobile(String digits) => RegExp(r'^[6-9]\d{9}$').hasMatch(digits);

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

enum _Step { welcome, phone, otp, profile, privacy }

class _OnboardingScreenState extends State<OnboardingScreen> {
  _Step _step = _Step.welcome;
  String _phone = '';
  String? _devCode;
  String _name = '';
  Mode _mode = Mode.general;

  static const _setupSteps = [_Step.phone, _Step.otp, _Step.profile, _Step.privacy];

  void _go(_Step s) => setState(() => _step = s);

  void _back() {
    final i = _Step.values.indexOf(_step);
    if (i > 0) _go(_Step.values[i - 1]);
  }

  Future<void> _finish() async {
    try {
      await AppScope.read(context).completeOnboarding(name: _name, defaultMode: _mode);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final setupIndex = _setupSteps.indexOf(_step);
    final body = switch (_step) {
      _Step.welcome => _Welcome(onDone: () => _go(_Step.phone)),
      _Step.phone => _PhoneStep(
        initial: _phone,
        onSent: (p, devCode) {
          _phone = p;
          _devCode = devCode;
          _go(_Step.otp);
        },
      ),
      _Step.otp => _OtpStep(
        phone: _phone,
        devCode: _devCode,
        onEdit: () => _go(_Step.phone),
        // Returning users with a finished profile go straight into the app.
        onVerified: (returning) {
          if (!returning) _go(_Step.profile);
        },
      ),
      _Step.profile => _ProfileStep(
        initialName: _name,
        initialMode: _mode,
        onDone: (name, mode) {
          _name = name;
          _mode = mode;
          _go(_Step.privacy);
        },
      ),
      _Step.privacy => _PrivacyStep(onDone: _finish),
    };

    return PopScope(
      canPop: _step == _Step.welcome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: _step == _Step.welcome
            ? null
            : AppBar(
                leading: IconButton(icon: const Icon(Icons.arrow_back), tooltip: 'Back', onPressed: _back),
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(24),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(VSpace.lg, 0, VSpace.lg, VSpace.md),
                    child: Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(VRadius.pill),
                            child: LinearProgressIndicator(
                              value: (setupIndex + 1) / _setupSteps.length,
                              minHeight: 6,
                              backgroundColor: VColors.n2,
                            ),
                          ),
                        ),
                        const SizedBox(width: VSpace.md),
                        Text('Step ${setupIndex + 1} of ${_setupSteps.length}', style: VText.caption.copyWith(fontSize: 13)),
                      ],
                    ),
                  ),
                ),
              ),
        body: SafeArea(top: _step == _Step.welcome, child: body),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _Welcome extends StatefulWidget {
  final VoidCallback onDone;
  const _Welcome({required this.onDone});

  @override
  State<_Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<_Welcome> {
  final _pages = PageController();
  int _page = 0;

  static const _slides = [
    ('welcome_notebook', 'Never forget a conversation', 'Get summaries, decisions and tasks from every talk — automatically.'),
    ('welcome_language', 'Speaks your language', 'Hindi, English or Hinglish — mix them freely. ${Copy.appName} keeps up.'),
    ('welcome_private', 'Private by design', '${Copy.audioPromise}. You decide what to keep and share.'),
  ];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _slides.length - 1;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: VSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 48,
            child: Align(
              alignment: Alignment.centerRight,
              // Hidden on the last slide (review fix).
              child: last ? null : TextButton(onPressed: widget.onDone, child: const Text('Skip')),
            ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pages,
              itemCount: _slides.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) {
                final (img, title, body) = _slides[i];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Spacer(),
                    Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(VRadius.sheet),
                        child: Image.asset('assets/illustrations/$img.png', height: 240, fit: BoxFit.contain),
                      ),
                    ),
                    const Spacer(),
                    Text(title, style: VText.display),
                    const SizedBox(height: VSpace.md),
                    Text(body, style: VText.body.copyWith(color: VColors.n7, fontSize: 17)),
                    const SizedBox(height: VSpace.xl),
                  ],
                );
              },
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < _slides.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.only(right: 6),
                  width: i == _page ? 24 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i == _page ? VColors.primary : VColors.n4,
                    borderRadius: BorderRadius.circular(VRadius.pill),
                  ),
                ),
            ],
          ),
          const SizedBox(height: VSpace.xl),
          FilledButton(
            onPressed: last
                ? widget.onDone
                : () => _pages.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
            child: Text(last ? 'Get started' : 'Next'),
          ),
          const SizedBox(height: VSpace.lg),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _StepScaffold extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final Widget button;
  const _StepScaffold({required this.title, this.subtitle, required this.children, required this.button});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(VSpace.lg, VSpace.sm, VSpace.lg, VSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              children: [
                Text(title, style: VText.display),
                if (subtitle != null) ...[
                  const SizedBox(height: VSpace.sm),
                  Text(subtitle!, style: VText.body.copyWith(color: VColors.n7)),
                ],
                const SizedBox(height: VSpace.xl),
                ...children,
              ],
            ),
          ),
          button,
        ],
      ),
    );
  }
}

class _PhoneStep extends StatefulWidget {
  final String initial;
  final void Function(String phone, String? devCode) onSent;
  const _PhoneStep({required this.initial, required this.onSent});

  @override
  State<_PhoneStep> createState() => _PhoneStepState();
}

class _PhoneStepState extends State<_PhoneStep> {
  late final _ctrl = TextEditingController(text: widget.initial);
  bool _sending = false;
  String? _error;

  String get _digits => _ctrl.text.replaceAll(RegExp(r'\D'), '');

  Future<void> _send() async {
    if (!isValidIndianMobile(_digits)) {
      setState(() => _error = 'Enter a 10-digit mobile number');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final devCode = await AppScope.read(context).requestOtp(_digits);
      if (mounted) widget.onSent(_digits, devCode);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _StepScaffold(
      title: 'Sign up or log in',
      subtitle: 'We\'ll send a 6-digit code to verify your number.',
      button: FilledButton(
        onPressed: _sending || _digits.length != 10 ? null : _send,
        child: _sending
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: VColors.onPrimary))
            : const Text('Send code'),
      ),
      children: [
        Text('Mobile number', style: VText.label),
        const SizedBox(height: VSpace.sm),
        TextField(
          controller: _ctrl,
          autofocus: true,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumberNational],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
          style: VText.body.copyWith(fontSize: 18, letterSpacing: 1),
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _send(),
          decoration: InputDecoration(
            hintText: '98765 43210',
            errorText: _error,
            prefixIcon: const Padding(
              padding: EdgeInsets.only(left: 16, right: 8),
              child: Text('+91', style: TextStyle(fontSize: 18, color: VColors.n9)),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
          ),
        ),
        const SizedBox(height: VSpace.xl),
        Text('By continuing, you agree to our Terms and Privacy Policy.', style: VText.caption.copyWith(fontSize: 13)),
      ],
    );
  }
}

class _OtpStep extends StatefulWidget {
  final String phone;
  final String? devCode;
  final VoidCallback onEdit;
  final ValueChanged<bool> onVerified;
  const _OtpStep({required this.phone, required this.devCode, required this.onEdit, required this.onVerified});

  @override
  State<_OtpStep> createState() => _OtpStepState();
}

class _OtpStepState extends State<_OtpStep> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  bool _verifying = false;
  String? _error;
  int _resendIn = 30;
  Timer? _timer;
  late String? _devCode = widget.devCode;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _resendIn = 30);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
  }

  Future<void> _verify() async {
    if (_ctrl.text.length != 6 || _verifying) return;
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final returning = await AppScope.read(context).verifyOtp(widget.phone, _ctrl.text);
      if (!mounted) return;
      setState(() => _verifying = false);
      widget.onVerified(returning);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _error = e.message;
      });
    }
  }

  Future<void> _resend() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final code = await AppScope.read(context).requestOtp(widget.phone);
      _ctrl.clear();
      _startTimer();
      setState(() => _devCode = code);
      messenger.showSnackBar(const SnackBar(content: Text('New code sent')));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.phone;
    return _StepScaffold(
      title: 'Enter the code',
      button: FilledButton(
        onPressed: _ctrl.text.length == 6 && !_verifying ? _verify : null,
        child: _verifying
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: VColors.onPrimary))
            : const Text('Verify'),
      ),
      children: [
        Row(
          children: [
            Flexible(
              child: Text('Sent to +91 ${p.substring(0, 5)} ${p.substring(5)}', style: VText.body.copyWith(color: VColors.n7)),
            ),
            TextButton(onPressed: widget.onEdit, child: const Text('Edit')),
          ],
        ),
        const SizedBox(height: VSpace.md),
        // One hidden field drives six boxes, so paste and SMS autofill both work.
        Stack(
          children: [
            Opacity(
              opacity: 0,
              child: TextField(
                controller: _ctrl,
                focusNode: _focus,
                autofocus: true,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                onChanged: (v) {
                  setState(() => _error = null);
                  if (v.length == 6) _verify();
                },
              ),
            ),
            GestureDetector(
              onTap: () => _focus.requestFocus(),
              child: Semantics(
                label: 'One-time code, ${_ctrl.text.length} of 6 digits entered',
                child: Row(
                  children: [
                    for (var i = 0; i < 6; i++) ...[
                      if (i > 0) const SizedBox(width: VSpace.sm),
                      Expanded(
                        child: Container(
                          height: 60,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: VColors.n0,
                            borderRadius: BorderRadius.circular(VRadius.chip),
                            border: Border.all(
                              color: _error != null ? VColors.error : (i == _ctrl.text.length ? VColors.primary : VColors.n3),
                              width: i == _ctrl.text.length ? 2 : 1,
                            ),
                          ),
                          child: Text(i < _ctrl.text.length ? _ctrl.text[i] : '', style: VText.title),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: VSpace.sm),
          Text(
            _error!,
            style: VText.label.copyWith(color: VColors.error, fontWeight: FontWeight.w400),
          ),
        ],
        const SizedBox(height: VSpace.lg),
        if (_resendIn > 0)
          Text('Resend code in 0:${_resendIn.toString().padLeft(2, '0')}', style: VText.label.copyWith(color: VColors.n6))
        else
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: _resend, child: const Text('Resend code')),
          ),
        if (_devCode != null) ...[
          const SizedBox(height: VSpace.lg),
          Container(
            padding: const EdgeInsets.all(VSpace.md),
            decoration: BoxDecoration(color: VColors.accentContainer, borderRadius: BorderRadius.circular(VRadius.chip)),
            child: Text(
              'Test server: no SMS is sent. Your code is $_devCode',
              style: VText.label.copyWith(color: VColors.accentText),
            ),
          ),
        ],
      ],
    );
  }
}

class _ProfileStep extends StatefulWidget {
  final String initialName;
  final Mode initialMode;
  final void Function(String name, Mode mode) onDone;
  const _ProfileStep({required this.initialName, required this.initialMode, required this.onDone});

  @override
  State<_ProfileStep> createState() => _ProfileStepState();
}

class _ProfileStepState extends State<_ProfileStep> {
  late final _name = TextEditingController(text: widget.initialName);
  late Mode _mode = widget.initialMode;

  static const _roles = [
    (Mode.sales, 'Sales'),
    (Mode.doctor, 'Doctor'),
    (Mode.student, 'Student'),
    (Mode.business, 'Business owner'),
    (Mode.general, 'Something else'),
  ];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = _name.text.trim().length >= 2;
    return _StepScaffold(
      title: 'What should we call you?',
      button: FilledButton(
        onPressed: valid ? () => widget.onDone(_name.text.trim(), _mode) : null,
        child: const Text('Continue'),
      ),
      children: [
        Text('Your name', style: VText.label),
        const SizedBox(height: VSpace.sm),
        TextField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.name],
          style: VText.body,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(hintText: 'e.g. Arjun Shah'),
        ),
        const SizedBox(height: VSpace.xl),
        Text('What will you record most?', style: VText.label),
        const SizedBox(height: VSpace.sm),
        Wrap(
          spacing: VSpace.sm,
          runSpacing: VSpace.sm,
          children: [
            for (final (mode, label) in _roles)
              ChoiceChip(
                label: Text(label),
                selected: _mode == mode,
                onSelected: (_) => setState(() => _mode = mode),
                selectedColor: VColors.primaryContainer,
                labelStyle: VText.label.copyWith(color: _mode == mode ? VColors.primary : VColors.n8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(VRadius.chip),
                  side: const BorderSide(color: VColors.n3),
                ),
              ),
          ],
        ),
        const SizedBox(height: VSpace.sm),
        Text(
          'This sets the default mode for new recordings. You can change it any time.',
          style: VText.caption.copyWith(fontSize: 13),
        ),
      ],
    );
  }
}

class _PrivacyStep extends StatefulWidget {
  final VoidCallback onDone;
  const _PrivacyStep({required this.onDone});

  @override
  State<_PrivacyStep> createState() => _PrivacyStepState();
}

class _PrivacyStepState extends State<_PrivacyStep> {
  bool _agreed = false; // must start unticked (review fix — consent must be active)

  @override
  Widget build(BuildContext context) {
    return _StepScaffold(
      title: 'Your privacy, in plain words',
      button: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CheckboxListTile(
            value: _agreed,
            onChanged: (v) => setState(() => _agreed = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text('I\'ll tell people before I record them', style: VText.body),
          ),
          const SizedBox(height: VSpace.sm),
          FilledButton(onPressed: _agreed ? widget.onDone : null, child: const Text('Start using ${Copy.appName}')),
        ],
      ),
      children: [
        Card(
          child: Column(
            children: [
              for (final (i, row) in Copy.privacyPoints.indexed) ...[
                if (i > 0) const Divider(indent: 72),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: VSpace.lg, vertical: VSpace.xs),
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(color: VColors.primaryContainer, shape: BoxShape.circle),
                    child: Icon(row.$1, color: VColors.primary),
                  ),
                  title: Text(row.$2, style: VText.body.copyWith(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    row.$3,
                    style: VText.label.copyWith(color: VColors.n7, fontWeight: FontWeight.w400),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
