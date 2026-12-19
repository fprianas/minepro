import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Opens a digital MinePro ID modal displaying a scannable QR Code and Code-128 Barcode
/// for the user's unique 5-character alphanumeric [UserProfile.userCode].
Future<void> showUserBarcodeDialog(
  BuildContext context, {
  required UserProfile user,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _UserBarcodeDialog(user: user),
  );
}

class _UserBarcodeDialog extends StatefulWidget {
  final UserProfile user;

  const _UserBarcodeDialog({required this.user});

  @override
  State<_UserBarcodeDialog> createState() => _UserBarcodeDialogState();
}

class _UserBarcodeDialogState extends State<_UserBarcodeDialog> {
  bool _linearMode = false;

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    final user = widget.user;
    final code = user.userCode.trim().toUpperCase();
    final spacedCode = code.split('').join(' ');

    return Dialog(
      backgroundColor: p.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: p.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Branded top header band
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [p.heroStart, p.heroMid, p.heroEnd],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                ),
                child: Row(
                  children: [
                    MineProAvatar(
                      fullName: user.fullName,
                      avatarUrl: user.avatarUrl,
                      radius: 22,
                      showBorder: true,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.heroText,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            [
                              '@${user.username}',
                              if (user.siteLocation.isNotEmpty)
                                user.siteLocation,
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.heroTextMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.close_rounded, color: p.heroText),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  children: [
                    // Switch between 2D QR Code & 1D Code-128 Barcode
                    Wrap(
                      spacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        ChoiceChip(
                          avatar: const Icon(Icons.qr_code_2_rounded, size: 16),
                          label: const Text('QR Code'),
                          selected: !_linearMode,
                          onSelected: (_) =>
                              setState(() => _linearMode = false),
                        ),
                        ChoiceChip(
                          avatar: const Icon(Icons.view_week_outlined, size: 16),
                          label: const Text('Barcode'),
                          selected: _linearMode,
                          onSelected: (_) =>
                              setState(() => _linearMode = true),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    // Crisp white scan pad so camera/scanner reads accurately in both Light & Dark themes
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: p.border),
                        boxShadow: [
                          BoxShadow(
                            color: p.cardShadow,
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          if (!_linearMode)
                            QrImageView(
                              data: code,
                              version: QrVersions.auto,
                              size: 184,
                              backgroundColor: Colors.white,
                              eyeStyle: const QrEyeStyle(
                                eyeShape: QrEyeShape.square,
                                color: Color(0xFF0F172A),
                              ),
                              dataModuleStyle: const QrDataModuleStyle(
                                dataModuleShape: QrDataModuleShape.square,
                                color: Color(0xFF0F172A),
                              ),
                            )
                          else
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Code128BarcodeView(
                                data: code,
                                height: 92,
                              ),
                            ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              spacedCode,
                              style: const TextStyle(
                                color: Color(0xFF0F172A),
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Tunjukkan barcode ini ke rekan kerja atau admin perusahaan untuk pencarian cepat & integrasi MinePro.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: code));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Kode MinePro $code disalin'),
                                ),
                              );
                            },
                            icon: const Icon(Icons.copy_rounded, size: 17),
                            label: const Text('Salin Kode'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Tutup'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pure-Dart ISO/IEC 15417 Code-128B linear barcode widget (zero native dependencies).
class Code128BarcodeView extends StatelessWidget {
  final String data;
  final double height;

  const Code128BarcodeView({
    super.key,
    required this.data,
    this.height = 88,
  });

  @override
  Widget build(BuildContext context) {
    final modules = encodeCode128B(data);
    return SizedBox(
      width: double.infinity,
      height: height,
      child: CustomPaint(
        painter: _Code128Painter(modules: modules),
      ),
    );
  }
}

/// Encodes ASCII string (chars 32..126) into binary bar/space module list using Code 128 Set B.
List<bool> encodeCode128B(String input) {
  final text = input.trim().isEmpty ? 'MINE0' : input.trim();
  final codes = <int>[104]; // Start Code B
  int checksum = 104;
  for (int i = 0; i < text.length; i++) {
    final raw = text.codeUnitAt(i);
    final val = (raw >= 32 && raw <= 126) ? (raw - 32) : 16; // fallback '0'
    codes.add(val);
    checksum += val * (i + 1);
  }
  codes.add(checksum % 103);
  codes.add(106); // Stop pattern

  final modules = <bool>[];
  for (final code in codes) {
    final pattern = _code128Patterns[code];
    bool isBar = true;
    for (int i = 0; i < pattern.length; i++) {
      final width = pattern.codeUnitAt(i) - 48;
      for (int w = 0; w < width; w++) {
        modules.add(isBar);
      }
      isBar = !isBar;
    }
  }
  return modules;
}

class _Code128Painter extends CustomPainter {
  final List<bool> modules;

  const _Code128Painter({required this.modules});

  @override
  void paint(Canvas canvas, Size size) {
    if (modules.isEmpty) return;
    // Include 6-module quiet zone on each side
    const quiet = 6;
    final total = modules.length + quiet * 2;
    final unitWidth = size.width / total;
    final barPaint = Paint()..color = const Color(0xFF0F172A);

    for (int i = 0; i < modules.length; i++) {
      if (!modules[i]) continue;
      final x = (i + quiet) * unitWidth;
      canvas.drawRect(
        Rect.fromLTWH(x, 0, unitWidth + 0.15, size.height),
        barPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Code128Painter oldDelegate) =>
      oldDelegate.modules != modules;
}

// Standard ISO/IEC 15417 Code 128 symbol patterns (0..106)
const List<String> _code128Patterns = [
  '212222', '222122', '222221', '121223', '121322', '131222', '122213', '122312',
  '132212', '221213', '221312', '231212', '112232', '122132', '122231', '113222',
  '123122', '123221', '223211', '221132', '221231', '213212', '223112', '312131',
  '311222', '321122', '321221', '312212', '322112', '322211', '212123', '212321',
  '232121', '111323', '131123', '131321', '112313', '132113', '132311', '211313',
  '231113', '231311', '112133', '112331', '132131', '113123', '113321', '133121',
  '313121', '211331', '231131', '213113', '213311', '213131', '311123', '311321',
  '331121', '312113', '312311', '332111', '314111', '221411', '431111', '111224',
  '111422', '121124', '121421', '141122', '141221', '112214', '112412', '122114',
  '122411', '142112', '142211', '241211', '221114', '413111', '241112', '134111',
  '111242', '121142', '121241', '114212', '124112', '124211', '411212', '421112',
  '421211', '212141', '214121', '412121', '111143', '111341', '131141', '114113',
  '114311', '411113', '411311', '113141', '114131', '311141', '411131', '211412',
  '211214', '211232', '2331112',
];
