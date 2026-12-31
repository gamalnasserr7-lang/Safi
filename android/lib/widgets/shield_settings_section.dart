/// قسم «درع صافي» في الإعدادات: مفتاح الفلتر + PIN اختياري.
///
/// كل حاجة هنا حقيقية: المفتاح بيغيّر نفس القيمة اللي الفلتر بيقراها،
/// والـPIN بيتحقق منه فعليًا قبل الإطفاء أو التغيير.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/shield_settings.dart';
import '../services/shield_pin.dart';
import '../theme/app_theme.dart';

class ShieldSettingsSection extends StatefulWidget {
  const ShieldSettingsSection({
    super.key,
    required this.settings,
    required this.onChanged,
  });

  final ShieldSettings settings;

  /// بيحفظ الإعداد الجديد (التخزين في app.dart).
  final Future<void> Function(ShieldSettings settings) onChanged;

  @override
  State<ShieldSettingsSection> createState() => _ShieldSettingsSectionState();
}

class _ShieldSettingsSectionState extends State<ShieldSettingsSection> {
  final PinAttempts _attempts = PinAttempts();
  bool _busy = false;

  Future<bool> _askPin({required String title, String? hint}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _PinPrompt(
        title: title,
        hint: hint,
        attempts: _attempts,
        verify: (pin) {
          final saved = widget.settings.pin;
          return saved != null && saved.verify(pin);
        },
      ),
    );
    return ok ?? false;
  }

  Future<void> _toggle(bool value) async {
    if (_busy) return;
    if (!value && widget.settings.hasPin) {
      final ok = await _askPin(
        title: 'الرقم السري',
        hint: 'لازم الرقم السري قبل ما تقفل الدرع.',
      );
      if (!ok) return;
    }
    setState(() => _busy = true);
    await widget.onChanged(widget.settings.copyWith(enabled: value));
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _setOrChangePin() async {
    if (_busy) return;
    if (widget.settings.hasPin) {
      final ok = await _askPin(title: 'الرقم الحالي');
      if (!ok) return;
    }
    if (!mounted) return;
    final newPin = await showDialog<String>(
      context: context,
      builder: (_) => const _NewPinPrompt(),
    );
    if (newPin == null) return;
    setState(() => _busy = true);
    await widget.onChanged(
      widget.settings.copyWith(pin: ShieldPin.create(newPin)),
    );
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _removePin() async {
    if (_busy) return;
    final ok = await _askPin(title: 'الرقم الحالي');
    if (!ok) return;
    setState(() => _busy = true);
    await widget.onChanged(widget.settings.copyWith(clearPin: true));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const ValueKey<String>('shield-section'),
          margin: const EdgeInsets.fromLTRB(18, 0, 18, 12),
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
          decoration: BoxDecoration(
            color: SafiColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: SafiColors.line),
          ),
          // Material هنا: ListTile بيحتاج Material فوقه عشان الحبر (ink).
          child: Material(
            type: MaterialType.transparency,
            child: Column(
            children: [
              SwitchListTile(
                key: const ValueKey<String>('shield-toggle'),
                contentPadding: EdgeInsets.zero,
                value: settings.enabled,
                activeThumbColor: SafiColors.gold,
                onChanged: _busy ? null : _toggle,
                title: const Text(
                  'درع صافي',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: SafiColors.text,
                  ),
                ),
                subtitle: Text(
                  settings.enabled
                      ? 'بيوقف البحث والتنزيل لما النص أو الرابط يكون غير لائق.'
                      : 'الدرع مقفول. تقدر تشغّله في أي وقت من غير رقم.',
                  style: SafiText.meta,
                ),
              ),
              const Divider(height: 1, color: SafiColors.line),
              ListTile(
                key: const ValueKey<String>('shield-pin-row'),
                contentPadding: EdgeInsets.zero,
                onTap: _busy ? null : _setOrChangePin,
                title: const Text(
                  'رقم سري للدرع',
                  style: TextStyle(fontSize: 13, color: SafiColors.text),
                ),
                subtitle: Text(
                  settings.hasPin
                      ? 'مفعّل: لازم الرقم قبل إطفاء الدرع أو تغييره.'
                      : 'مفيش رقم. أي حد يفتح التطبيق يقدر يطفّي الدرع.',
                  style: SafiText.meta,
                ),
                trailing: Text(
                  settings.hasPin ? 'تغيير' : 'تعيين',
                  style: const TextStyle(
                    fontSize: 12,
                    color: SafiColors.gold,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (settings.hasPin)
                ListTile(
                  key: const ValueKey<String>('shield-pin-remove'),
                  contentPadding: EdgeInsets.zero,
                  onTap: _busy ? null : _removePin,
                  title: const Text(
                    'شيل الرقم',
                    style: TextStyle(fontSize: 13, color: SafiColors.text),
                  ),
                  trailing: const Icon(
                    Icons.lock_open_rounded,
                    size: 18,
                    color: SafiColors.muted,
                  ),
                ),
            ],
          ),
          ),
        ),
      ],
    );
  }
}


/// شاشة إدخال الرقم الحالي: بتتحقق من الرقم بنفسها وبتحتفظ بالكولداون.
class _PinPrompt extends StatefulWidget {
  const _PinPrompt({
    required this.title,
    required this.attempts,
    required this.verify,
    this.hint,
  });

  final String title;
  final String? hint;
  final PinAttempts attempts;
  final bool Function(String pin) verify;

  @override
  State<_PinPrompt> createState() => _PinPromptState();
}

class _PinPromptState extends State<_PinPrompt> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final locked = widget.attempts.isLocked(now);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: SafiColors.surface,
        title: Text(widget.title, style: const TextStyle(fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.hint != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(widget.hint!, style: SafiText.meta),
              ),
            TextField(
              key: const ValueKey<String>('shield-pin-field'),
              controller: _controller,
              autofocus: true,
              obscureText: true,
              enabled: !locked,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              style: const TextStyle(color: SafiColors.text),
              decoration: InputDecoration(
                hintText: '٤ لـ٦ أرقام',
                errorText: _error,
                errorMaxLines: 2,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const ValueKey<String>('shield-pin-ok'),
            onPressed: locked
                ? null
                : () {
                    final at = DateTime.now();
                    if (!widget.attempts.allow(at)) return;
                    final pin = _controller.text.trim();
                    if (widget.verify(pin)) {
                      widget.attempts.registerSuccess();
                      Navigator.of(context).pop(true);
                      return;
                    }
                    final left = widget.attempts.registerFailure(at);
                    setState(() {
                      _error = pinWrongMessage(cooldownSeconds: left);
                    });
                  },
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
  }
}

/// شاشة رقم جديد: بترجّع الرقم نفسه (مش محفوظ) لأبوه يحفظه مشفّر.
class _NewPinPrompt extends StatefulWidget {
  const _NewPinPrompt();

  @override
  State<_NewPinPrompt> createState() => _NewPinPromptState();
}

class _NewPinPromptState extends State<_NewPinPrompt> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: SafiColors.surface,
        title: const Text('رقم سري جديد', style: TextStyle(fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'الرقم بيتحفظ مشفّر على الجهاز، ومحدش يقدر يقراه، ولا إحنا.',
              style: SafiText.meta,
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey<String>('shield-pin-new'),
              controller: _controller,
              autofocus: true,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              style: const TextStyle(color: SafiColors.text),
              decoration: InputDecoration(
                hintText: '٤ لـ٦ أرقام',
                errorText: _error,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const ValueKey<String>('shield-pin-save'),
            onPressed: () {
              final pin = _controller.text.trim();
              if (!isValidShieldPin(pin)) {
                setState(() => _error = '٤ لـ٦ أرقام بس.');
                return;
              }
              Navigator.of(context).pop(pin);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }
}
