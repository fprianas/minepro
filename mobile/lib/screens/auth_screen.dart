import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';

class AuthScreen extends StatefulWidget {
  final ApiClient api;
  final void Function(UserProfile user) onAuthenticated;

  const AuthScreen({
    super.key,
    required this.api,
    required this.onAuthenticated,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isRegister = false;
  bool _obscurePassword = true;
  bool _loading = false;
  String? _error;
  String? _infoMessage;
  String? _pendingVerifyEmail;
  Timer? _resendTimer;
  int _resendCooldown = 0;
  int _resendsRemaining = 3;

  final _identifierController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _fullNameController = TextEditingController();
  final _jobTitleController = TextEditingController();
  final _companyController = TextEditingController();
  final _siteController = TextEditingController();
  final _otpController = TextEditingController();

  @override
  void dispose() {
    _resendTimer?.cancel();
    _identifierController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _fullNameController.dispose();
    _jobTitleController.dispose();
    _companyController.dispose();
    _siteController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
      _infoMessage = null;
    });

    try {
      final AuthResult result;
      if (_isRegister) {
        result = await widget.api.register(
          username: _usernameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
          fullName: _fullNameController.text.trim(),
          jobTitle: _jobTitleController.text.trim(),
          companyName: _companyController.text.trim(),
          siteLocation: _siteController.text.trim(),
        );
      } else {
        result = await widget.api.login(
          identifier: _identifierController.text.trim(),
          password: _passwordController.text,
        );
      }

      if (!mounted) return;
      if (result.requiresVerification) {
        setState(() {
          _pendingVerifyEmail = result.email;
          _resendsRemaining = result.resendsRemaining;
          _otpController.clear();
          _infoMessage =
              'Kode verifikasi 6 digit telah dikirim ke ${result.email}.';
        });
        _startResendCooldown(result.retryAfterSeconds);
        return;
      }
      if (result.user != null) {
        widget.onAuthenticated(result.user!);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _verifyOtp() async {
    final email = _pendingVerifyEmail;
    if (email == null) return;

    setState(() {
      _loading = true;
      _error = null;
      _infoMessage = null;
    });

    try {
      final user = await widget.api.verifyEmail(
        email: email,
        code: _otpController.text.trim(),
      );
      if (!mounted) return;
      widget.onAuthenticated(user);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  void _startResendCooldown(int seconds) {
    _resendTimer?.cancel();
    if (seconds <= 0) {
      if (mounted) setState(() => _resendCooldown = 0);
      return;
    }
    if (mounted) setState(() => _resendCooldown = seconds);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        timer.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown--);
      }
    });
  }

  Future<void> _resendOtp() async {
    final email = _pendingVerifyEmail;
    if (email == null || _resendCooldown > 0 || _resendsRemaining <= 0) return;

    setState(() {
      _loading = true;
      _error = null;
      _infoMessage = null;
    });

    try {
      final res = await widget.api.resendVerification(email);
      if (!mounted) return;
      setState(() {
        _resendsRemaining = res.resendsRemaining;
        _infoMessage = _resendsRemaining > 0
            ? 'Kode verifikasi baru telah dikirim ke $email (sisa kirim ulang: $_resendsRemaining kali).'
            : 'Kode verifikasi baru telah dikirim ke $email (batas kirim ulang 3 kali telah digunakan).';
      });
      if (_resendsRemaining > 0) {
        _startResendCooldown(res.cooldownSeconds);
      } else {
        _resendTimer?.cancel();
        setState(() => _resendCooldown = 0);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      final rem = (e.data?['resends_remaining'] as num?)?.toInt();
      final wait = (e.data?['retry_after_seconds'] as num?)?.toInt();
      setState(() {
        if (rem != null) _resendsRemaining = rem;
        _error = e.message;
      });
      if (wait != null && wait > 0) {
        _startResendCooldown(wait);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFF0E1B24),
              MineProColors.canvasDark,
              Color(0xFF080F14),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  children: [
                    const MineProLogo(size: 80, showGlow: true),
                    const SizedBox(height: 16),
                    Text(
                      'Mine Pro',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: MineProColors.textPrimary,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: MineProColors.brandGold.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: MineProColors.brandGold.withValues(alpha: 0.35),
                        ),
                      ),
                      child: const Text(
                        'Jaringan Profesional Pekerja Tambang',
                        style: TextStyle(
                          color: MineProColors.brandGoldSoft,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: MineProColors.surfaceDark,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: MineProColors.borderSubtle),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.35),
                            blurRadius: 24,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: _pendingVerifyEmail != null
                          ? _buildVerifyView(context)
                          : _buildAuthForm(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVerifyView(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: MineProColors.brandGold.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.mark_email_read_outlined,
              size: 40,
              color: MineProColors.brandGold,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Verifikasi Email',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          'Masukkan kode 6 digit yang kami kirim ke\n$_pendingVerifyEmail',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: MineProColors.textSecondary,
            fontSize: 13.5,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _otpController,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 24,
            letterSpacing: 10,
            fontWeight: FontWeight.w800,
          ),
          decoration: const InputDecoration(
            hintText: '••••••',
            counterText: '',
          ),
        ),
        if (_infoMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: MineProColors.brandGold.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: MineProColors.brandGold.withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              _infoMessage!,
              style: const TextStyle(
                color: MineProColors.brandGoldSoft,
                fontSize: 13,
              ),
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          _ErrorBanner(message: _error!),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _loading ? null : _verifyOtp,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: _loading
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: MineProColors.canvasDark,
                    ),
                  )
                : const Text('Verifikasi & Masuk'),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _loading
                  ? null
                  : () {
                      _resendTimer?.cancel();
                      setState(() {
                        _pendingVerifyEmail = null;
                        _resendCooldown = 0;
                        _error = null;
                        _infoMessage = null;
                      });
                    },
              child: const Text('Kembali'),
            ),
            TextButton(
              onPressed: (_loading ||
                      _resendCooldown > 0 ||
                      _resendsRemaining <= 0)
                  ? null
                  : _resendOtp,
              child: Text(
                _resendsRemaining <= 0
                    ? 'Batas Kirim Ulang (0/3)'
                    : _resendCooldown > 0
                        ? 'Kirim Ulang (${_resendCooldown}d • $_resendsRemaining/3)'
                        : 'Kirim Ulang ($_resendsRemaining/3)',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAuthForm(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: MineProColors.canvasDark,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: MineProColors.borderSubtle),
          ),
          child: Row(
            children: [
              Expanded(
                child: _SegmentButton(
                  label: 'Masuk',
                  selected: !_isRegister,
                  onTap: _loading
                      ? null
                      : () => setState(() {
                            _isRegister = false;
                            _error = null;
                          }),
                ),
              ),
              Expanded(
                child: _SegmentButton(
                  label: 'Daftar Akun',
                  selected: _isRegister,
                  onTap: _loading
                      ? null
                      : () => setState(() {
                            _isRegister = true;
                            _error = null;
                          }),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (_isRegister) ...[
          TextField(
            controller: _fullNameController,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Nama Lengkap',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _usernameController,
            decoration: const InputDecoration(
              labelText: 'Username (huruf kecil, angka, _)',
              prefixIcon: Icon(Icons.alternate_email_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email Aktif (untuk OTP)',
              prefixIcon: Icon(Icons.email_outlined),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Info Pekerjaan Tambang (Opsional)',
            style: TextStyle(
              color: MineProColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _jobTitleController,
            decoration: const InputDecoration(
              labelText: 'Jabatan (misal: HSE Officer / Foreman)',
              prefixIcon: Icon(Icons.engineering_outlined),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _companyController,
                  decoration: const InputDecoration(
                    labelText: 'Perusahaan',
                    prefixIcon: Icon(Icons.business_outlined),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _siteController,
                  decoration: const InputDecoration(
                    labelText: 'Lokasi Site',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                ),
              ),
            ],
          ),
        ] else ...[
          TextField(
            controller: _identifierController,
            decoration: const InputDecoration(
              labelText: 'Email atau Username',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          decoration: InputDecoration(
            labelText: 'Password (min. 8 karakter)',
            prefixIcon: const Icon(Icons.lock_outline_rounded),
            suffixIcon: IconButton(
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          _ErrorBanner(message: _error!),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _loading ? null : _submit,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: _loading
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: MineProColors.canvasDark,
                    ),
                  )
                : Text(_isRegister ? 'Daftar & Kirim OTP' : 'Masuk ke Mine Pro'),
          ),
        ),
      ],
    );
  }
}

class _SegmentButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _SegmentButton({
    required this.label,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? MineProColors.brandGold : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
            color: selected
                ? MineProColors.canvasDark
                : MineProColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;

  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: MineProColors.brandRed.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: MineProColors.brandRed.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: Color(0xFFFCA5A5),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFFFCA5A5),
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
