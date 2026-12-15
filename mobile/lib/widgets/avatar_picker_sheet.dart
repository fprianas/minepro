import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';
import 'package:minepro_app/widgets/miner_avatar.dart';

/// Opens a modal bottom sheet allowing the user to either pick/upload a profile
/// photo or customize a mining worker avatar (male/female, helmet & vest color).
///
/// Returns the resulting `avatar_url` string (`https://...`, `minepro-avatar:...`,
/// or `''` to reset to initials), or `null` if cancelled.
Future<String?> showAvatarPickerSheet(
  BuildContext context, {
  required ApiClient api,
  required UserProfile user,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: MineProColors.surfaceDark,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _AvatarPickerSheet(api: api, user: user),
  );
}

class _AvatarPickerSheet extends StatefulWidget {
  final ApiClient api;
  final UserProfile user;

  const _AvatarPickerSheet({required this.api, required this.user});

  @override
  State<_AvatarPickerSheet> createState() => _AvatarPickerSheetState();
}

class _AvatarPickerSheetState extends State<_AvatarPickerSheet> {
  final _picker = ImagePicker();
  late bool _isPhotoMode;
  late MinerAvatarSpec _spec;
  XFile? _pickedFile;
  Uint8List? _pickedBytes;
  bool _uploading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existingSpec = MinerAvatarSpec.tryParse(widget.user.avatarUrl);
    _spec = existingSpec ?? const MinerAvatarSpec();
    _isPhotoMode =
        existingSpec == null && widget.user.avatarUrl.trim().isNotEmpty;
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pickedFile = file;
        _pickedBytes = bytes;
        _isPhotoMode = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Gagal memilih gambar: $e');
    }
  }

  Future<void> _savePhoto() async {
    final file = _pickedFile;
    if (file == null) {
      Navigator.pop(context, widget.user.avatarUrl);
      return;
    }
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final url = await widget.api.uploadMedia(file);
      if (!mounted) return;
      Navigator.pop(context, url);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _uploading = false);
      }
    }
  }

  Widget _buildPreview() {
    final Widget inner;
    if (!_isPhotoMode) {
      inner = MinerAvatarGraphic(spec: _spec, size: 108);
    } else if (_pickedBytes != null) {
      inner = ClipOval(
        child: Image.memory(
          _pickedBytes!,
          width: 108,
          height: 108,
          fit: BoxFit.cover,
        ),
      );
    } else {
      inner = MineProAvatar(
        fullName: widget.user.fullName,
        avatarUrl: widget.user.avatarUrl,
        radius: 54,
      );
    }

    return Center(
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: [MineProColors.brandGold, MineProColors.brandRed],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: CircleAvatar(
          radius: 54,
          backgroundColor: MineProColors.canvasDark,
          child: inner,
        ),
      ),
    );
  }

  Widget _buildColorRow({
    required String title,
    required List<AvatarColorOption> options,
    required Color selected,
    required ValueChanged<Color> onSelected,
  }) {
    final selectedLabel = options
        .where((o) => o.color.toARGB32() == selected.toARGB32())
        .map((o) => o.label)
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
            if (selectedLabel != null)
              Text(
                selectedLabel,
                style: const TextStyle(
                  color: MineProColors.brandGoldSoft,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final opt in options)
              GestureDetector(
                onTap: () => onSelected(opt.color),
                child: Tooltip(
                  message: opt.label,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: opt.color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: opt.color.toARGB32() == selected.toARGB32()
                            ? MineProColors.brandGold
                            : MineProColors.borderSubtle,
                        width:
                            opt.color.toARGB32() == selected.toARGB32() ? 3 : 1.5,
                      ),
                      boxShadow: opt.color.toARGB32() == selected.toARGB32()
                          ? [
                              BoxShadow(
                                color: MineProColors.brandGold
                                    .withValues(alpha: 0.4),
                                blurRadius: 8,
                              ),
                            ]
                          : null,
                    ),
                    child: opt.color.toARGB32() == selected.toARGB32()
                        ? Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: opt.color.computeLuminance() > 0.55
                                ? Colors.black
                                : Colors.white,
                          )
                        : null,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: MineProColors.borderSubtle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Foto & Avatar Pekerja Tambang',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 14),
            _buildPreview(),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  icon: Icon(Icons.engineering_rounded, size: 18),
                  label: Text('Avatar Tambang'),
                ),
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.photo_camera_outlined, size: 18),
                  label: Text('Foto Profil'),
                ),
              ],
              selected: {_isPhotoMode},
              onSelectionChanged: _uploading
                  ? null
                  : (sel) => setState(() {
                        _isPhotoMode = sel.first;
                        _error = null;
                      }),
            ),
            const SizedBox(height: 16),
            if (!_isPhotoMode) ...[
              const Text(
                'Karakter',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    selected: _spec.gender == MinerGender.male,
                    onSelected: (_) => setState(
                      () => _spec = _spec.copyWith(gender: MinerGender.male),
                    ),
                    avatar: const Icon(Icons.male_rounded, size: 18),
                    label: const Text('Laki-laki'),
                  ),
                  ChoiceChip(
                    selected: _spec.gender == MinerGender.female,
                    onSelected: (_) => setState(
                      () => _spec = _spec.copyWith(gender: MinerGender.female),
                    ),
                    avatar: const Icon(Icons.female_rounded, size: 18),
                    label: const Text('Perempuan'),
                  ),
                  ChoiceChip(
                    selected: _spec.gender == MinerGender.hijab,
                    onSelected: (_) => setState(
                      () => _spec = _spec.copyWith(gender: MinerGender.hijab),
                    ),
                    avatar: const Icon(Icons.face_3_rounded, size: 18),
                    label: const Text('Berkerudung'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildColorRow(
                title: 'Warna Kulit',
                options: MinerAvatarSpec.skinColors,
                selected: _spec.skinColor,
                onSelected: (c) =>
                    setState(() => _spec = _spec.copyWith(skinColor: c)),
              ),
              if (_spec.gender == MinerGender.hijab) ...[
                const SizedBox(height: 16),
                _buildColorRow(
                  title: 'Warna Kerudung',
                  options: MinerAvatarSpec.hijabColors,
                  selected: _spec.hijabColor,
                  onSelected: (c) =>
                      setState(() => _spec = _spec.copyWith(hijabColor: c)),
                ),
              ],
              const SizedBox(height: 16),
              const Text(
                'Kacamata Safety',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    selected: _spec.glasses == MinerGlasses.none,
                    onSelected: (_) => setState(
                      () => _spec = _spec.copyWith(glasses: MinerGlasses.none),
                    ),
                    label: const Text('Tanpa'),
                  ),
                  ChoiceChip(
                    selected: _spec.glasses == MinerGlasses.clear,
                    onSelected: (_) => setState(
                      () => _spec = _spec.copyWith(glasses: MinerGlasses.clear),
                    ),
                    label: const Text('Safety Bening'),
                  ),
                  ChoiceChip(
                    selected: _spec.glasses == MinerGlasses.tinted,
                    onSelected: (_) => setState(
                      () =>
                          _spec = _spec.copyWith(glasses: MinerGlasses.tinted),
                    ),
                    label: const Text('Safety Hitam'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildColorRow(
                title: 'Warna Helm Proyek',
                options: MinerAvatarSpec.helmetColors,
                selected: _spec.helmetColor,
                onSelected: (c) =>
                    setState(() => _spec = _spec.copyWith(helmetColor: c)),
              ),
              const SizedBox(height: 16),
              _buildColorRow(
                title: 'Warna Rompi Safety',
                options: MinerAvatarSpec.vestColors,
                selected: _spec.vestColor,
                onSelected: (c) =>
                    setState(() => _spec = _spec.copyWith(vestColor: c)),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _uploading
                    ? null
                    : () => Navigator.pop(context, _spec.encode()),
                icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Pakai Avatar Ini'),
                ),
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _uploading
                          ? null
                          : () => _pickImage(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('Dari Galeri'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _uploading
                          ? null
                          : () => _pickImage(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined, size: 18),
                      label: const Text('Kamera'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: (_uploading || _pickedFile == null)
                    ? null
                    : _savePhoto,
                icon: _uploading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: MineProColors.canvasDark,
                        ),
                      )
                    : const Icon(Icons.cloud_upload_outlined, size: 18),
                label: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    _uploading
                        ? 'Mengunggah Foto...'
                        : _pickedFile != null
                            ? 'Simpan Foto Profil'
                            : 'Pilih Foto Terlebih Dahulu',
                  ),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ],
            if (widget.user.avatarUrl.isNotEmpty) ...[
              const SizedBox(height: 6),
              TextButton(
                onPressed: _uploading ? null : () => Navigator.pop(context, ''),
                child: const Text(
                  'Reset ke Inisial Nama',
                  style: TextStyle(color: MineProColors.textSecondary),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
