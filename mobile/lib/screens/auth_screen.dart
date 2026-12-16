import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';

class AuthScreen extends StatefulWidget {
  final ApiClient api;
  final MineProThemeController? themeController;
  final void Function(UserProfile user) onAuthenticated;

  const AuthScreen({
    super.key,
    required this.api,
    this.themeController,
    required this.onAuthenticated,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isRegister = false;
  bool _isForgotPassword = false;
  bool _obscurePassword = true;
  bool _obscureNewPassword = true;
  bool _loading = false;
  String? _error;
  String? _infoMessage;
  String? _pendingVerifyEmail;
  String? _pendingResetEmail;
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
  final _resetEmailController = TextEditingController();
  final _resetCodeController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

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
    _resetEmailController.dispose();
    _resetCodeController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isRegister) {
      final fullName = _fullNameController.text.trim();
      final username = _usernameController.text.trim().toLowerCase();
      final email = _emailController.text.trim();
      final pass = _passwordController.text;
      if (fullName.isEmpty) {
        setState(() => _error = 'Nama lengkap wajib diisi.');
        return;
      }
      if (!RegExp(r'^[a-z0-9_]{3,32}$').hasMatch(username)) {
        setState(
          () => _error =
              'Username harus 3-32 karakter huruf kecil, angka, atau underscore (_).',
        );
        return;
      }
      if (!email.contains('@') || email.length < 5) {
        setState(() => _error = 'Masukkan alamat email aktif yang valid.');
        return;
      }
      if (pass.length < 8) {
        setState(() => _error = 'Password minimal 8 karakter.');
        return;
      }
    }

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
      final msg = e.toString();
      setState(() => _error = msg);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: MineProColors.brandRedDark,
        ),
      );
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

  Future<void> _requestPasswordReset() async {
    final email = (_pendingResetEmail ?? _resetEmailController.text).trim();
    if (!email.contains('@') || email.length < 5) {
      setState(() => _error = 'Masukkan alamat email terdaftar yang valid.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _infoMessage = null;
    });

    try {
      final res = await widget.api.forgotPassword(email);
      if (!mounted) return;
      setState(() {
        _pendingResetEmail = res.email;
        _resendsRemaining = res.resendsRemaining;
        _infoMessage =
            'Kode OTP reset password telah dikirim ke ${res.email}.';
      });
      _startResendCooldown(res.cooldownSeconds);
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
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitPasswordReset() async {
    final email = _pendingResetEmail;
    if (email == null) return;
    final code = _resetCodeController.text.trim();
    final newPass = _newPasswordController.text;
    final confirmPass = _confirmPasswordController.text;

    if (code.length != 6) {
      setState(() => _error = 'Masukkan kode OTP 6 digit dari email Anda.');
      return;
    }
    if (newPass.length < 8) {
      setState(() => _error = 'Password baru minimal 8 karakter.');
      return;
    }
    if (newPass != confirmPass) {
      setState(() => _error = 'Konfirmasi password baru tidak cocok.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _infoMessage = null;
    });

    try {
      final message = await widget.api.resetPassword(
        email: email,
        code: code,
        newPassword: newPass,
      );
      if (!mounted) return;
      _resendTimer?.cancel();
      setState(() {
        _isForgotPassword = false;
        _isRegister = false;
        _pendingResetEmail = null;
        _resendCooldown = 0;
        _identifierController.text = email;
        _passwordController.clear();
        _resetCodeController.clear();
        _newPasswordController.clear();
        _confirmPasswordController.clear();
        _infoMessage = message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    final isDark = widget.themeController?.isDark ?? p.isDark;

    return Scaffold(
      body: Stack(
        children: [
          // Top super-app curved gradient backdrop fading into theme canvas
          Container(
            height: 290,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [p.heroStart, p.heroMid, p.heroEnd],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.elliptical(420, 46),
              ),
            ),
          ),
          SafeArea(
            child: Stack(
              children: [
                if (widget.themeController != null)
                  Positioned(
                    top: 10,
                    right: 14,
                    child: Material(
                      color: Colors.white.withValues(alpha: 0.18),
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: isDark ? 'Mode Terang' : 'Mode Gelap',
                        onPressed: () => widget.themeController!.toggle(),
                        icon: Icon(
                          isDark
                              ? Icons.light_mode_rounded
                              : Icons.dark_mode_rounded,
                          color: p.heroText,
                        ),
                      ),
                    ),
                  ),
                Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        children: [
                          const MineProLogo(size: 80, showGlow: true),
                          const SizedBox(height: 14),
                          Text(
                            'Mine Pro',
                            style: Theme.of(context)
                                .textTheme
                                .headlineMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                  color: p.heroText,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              'Jaringan Profesional Pekerja Tambang',
                              style: TextStyle(
                                color: p.heroText,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Container(
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: p.surface,
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: p.border),
                              boxShadow: [
                                BoxShadow(
                                  color: p.cardShadow,
                                  blurRadius: 24,
                                  offset: const Offset(0, 12),
                                ),
                              ],
                            ),
                            child: _pendingVerifyEmail != null
                                ? _buildVerifyView(context)
                                : _isForgotPassword
                                    ? _buildForgotPasswordView(context)
                                    : _buildAuthForm(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerifyView(BuildContext context) {
    final p = context.minePro;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.accent.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.mark_email_read_outlined,
              size: 40,
              color: p.accentText,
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
          style: TextStyle(
            color: p.textSecondary,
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
          _InfoBanner(message: _infoMessage!),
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
                ? SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: p.onAccent,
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

  Widget _buildForgotPasswordView(BuildContext context) {
    final p = context.minePro;
    final isStep2 = _pendingResetEmail != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.accent.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.lock_reset_rounded,
              size: 40,
              color: p.accentText,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Reset Password',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          isStep2
              ? 'Masukkan kode OTP 6 digit yang kami kirim ke\n$_pendingResetEmail'
              : 'Masukkan email terdaftar akun Mine Pro Anda untuk menerima kode verifikasi OTP.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 13.5,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 18),
        if (!isStep2) ...[
          TextField(
            controller: _resetEmailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email Terdaftar',
              prefixIcon: Icon(Icons.email_outlined),
            ),
          ),
        ] else ...[
          TextField(
            controller: _resetCodeController,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              letterSpacing: 8,
              fontWeight: FontWeight.w800,
            ),
            decoration: const InputDecoration(
              labelText: 'Kode OTP (6 digit)',
              hintText: '••••••',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _newPasswordController,
            obscureText: _obscureNewPassword,
            decoration: InputDecoration(
              labelText: 'Password Baru (min. 8 karakter)',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                onPressed: () => setState(
                  () => _obscureNewPassword = !_obscureNewPassword,
                ),
                icon: Icon(
                  _obscureNewPassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _confirmPasswordController,
            obscureText: _obscureNewPassword,
            decoration: const InputDecoration(
              labelText: 'Ulangi Password Baru',
              prefixIcon: Icon(Icons.lock_outline_rounded),
            ),
          ),
        ],
        if (_infoMessage != null) ...[
          const SizedBox(height: 12),
          _InfoBanner(message: _infoMessage!),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          _ErrorBanner(message: _error!),
        ],
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _loading
              ? null
              : (isStep2 ? _submitPasswordReset : _requestPasswordReset),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: _loading
                ? SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: p.onAccent,
                    ),
                  )
                : Text(
                    isStep2
                        ? 'Simpan Password Baru'
                        : 'Kirim Kode OTP Reset',
                  ),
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
                        if (isStep2) {
                          _pendingResetEmail = null;
                          _resetCodeController.clear();
                        } else {
                          _isForgotPassword = false;
                        }
                        _resendCooldown = 0;
                        _error = null;
                        _infoMessage = null;
                      });
                    },
              child: const Text('Kembali'),
            ),
            if (isStep2)
              TextButton(
                onPressed: (_loading ||
                        _resendCooldown > 0 ||
                        _resendsRemaining <= 0)
                    ? null
                    : _requestPasswordReset,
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
    final p = context.minePro;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: p.cardElevated,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.border),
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
          Text(
            'Info Pekerjaan Tambang (Opsional)',
            style: TextStyle(
              color: p.textSecondary,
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
        if (!_isRegister) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _loading
                  ? null
                  : () {
                      final typed = _identifierController.text.trim();
                      if (typed.contains('@')) {
                        _resetEmailController.text = typed;
                      }
                      setState(() {
                        _isForgotPassword = true;
                        _pendingResetEmail = null;
                        _resendsRemaining = 3;
                        _resendCooldown = 0;
                        _error = null;
                        _infoMessage = null;
                      });
                    },
              child: const Text('Lupa Password?'),
            ),
          ),
        ],
        if (_infoMessage != null) ...[
          const SizedBox(height: 10),
          _InfoBanner(message: _infoMessage!),
        ],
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
                ? SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: p.onAccent,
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
    final p = context.minePro;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? p.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
            color: selected ? p.onAccent : p.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _InfoBanner extends StatelessWidget {
  final String message;

  const _InfoBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: p.accent.withValues(alpha: 0.45),
        ),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: p.accentText,
          fontSize: 13,
          fontWeight: FontWeight.w500,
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
    final p = context.minePro;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.danger.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: p.danger.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: p.danger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: p.danger,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
