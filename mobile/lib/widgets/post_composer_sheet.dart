import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/theme/minepro_theme.dart';

const postCategoryOptions = <(String, String)>[
  ('safety_k3', 'Safety / K3'),
  ('heavy_equipment', 'Alat Berat'),
  ('mining_ops', 'Mining Ops'),
  ('career', 'Karier'),
  ('general', 'Diskusi'),
];

/// Opens a modal bottom sheet for creating a new post or editing an existing one.
/// Returns `true` if a post was created or updated.
Future<bool> showPostComposerSheet({
  required BuildContext context,
  required ApiClient api,
  required UserProfile currentUser,
  PostItem? initialPost,
}) async {
  final isEdit = initialPost != null;
  final contentController = TextEditingController(
    text: initialPost?.content ?? '',
  );
  final locationController = TextEditingController(
    text: initialPost?.locationTag ?? currentUser.siteLocation,
  );
  final picker = ImagePicker();
  String category = initialPost?.category ?? 'safety_k3';
  if (!postCategoryOptions.any((c) => c.$1 == category)) {
    category = 'general';
  }
  String visibility = initialPost?.visibility ?? 'friends';
  String? existingMediaUrl =
      (initialPost != null && initialPost.mediaUrls.isNotEmpty)
          ? initialPost.mediaUrls.first
          : null;
  XFile? selectedImage;
  Uint8List? selectedBytes;
  bool saving = false;
  String? errorMsg;

  final p = context.minePro;

  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: p.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final sheetPalette = ctx.minePro;
        final hasPhoto = selectedBytes != null || existingMediaUrl != null;

        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 12,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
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
                      color: sheetPalette.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  isEdit ? 'Edit Postingan' : 'Buat Postingan Lapangan',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: postCategoryOptions
                      .map((c) => DropdownMenuItem(value: c.$1, child: Text(c.$2)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setSheetState(() => category = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: contentController,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText:
                        'Bagikan info lapangan, safety talk, alat berat, atau diskusi teknis...',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: locationController,
                  decoration: const InputDecoration(
                    labelText: 'Lokasi / Site',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Hanya Teman yang Disetujui',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    visibility == 'friends'
                        ? 'Hanya Anda dan teman yang sudah disetujui yang bisa melihat'
                        : 'Dapat dilihat semua pengguna Mine Pro',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: sheetPalette.textSecondary,
                    ),
                  ),
                  value: visibility == 'friends',
                  onChanged: (val) => setSheetState(
                    () => visibility = val ? 'friends' : 'public',
                  ),
                ),
                if (hasPhoto) ...[
                  const SizedBox(height: 8),
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: selectedBytes != null
                            ? Image.memory(
                                selectedBytes!,
                                height: 140,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              )
                            : Image.network(
                                existingMediaUrl!,
                                height: 140,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              ),
                      ),
                      Positioned(
                        top: 6,
                        right: 6,
                        child: IconButton.filled(
                          onPressed: saving
                              ? null
                              : () => setSheetState(() {
                                    selectedImage = null;
                                    selectedBytes = null;
                                    existingMediaUrl = null;
                                  }),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: saving
                          ? null
                          : () async {
                              final picked = await picker.pickImage(
                                source: ImageSource.gallery,
                                maxWidth: 1600,
                                imageQuality: 85,
                              );
                              if (picked != null) {
                                final bytes = await picked.readAsBytes();
                                setSheetState(() {
                                  selectedImage = picked;
                                  selectedBytes = bytes;
                                  existingMediaUrl = null;
                                });
                              }
                            },
                      icon: const Icon(Icons.photo_library_outlined),
                      label: Text(
                        hasPhoto ? 'Ganti Foto' : 'Lampirkan Foto',
                      ),
                    ),
                  ],
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorMsg!,
                    style: TextStyle(color: sheetPalette.danger, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          final text = contentController.text.trim();
                          if (text.isEmpty && !hasPhoto) {
                            setSheetState(
                              () => errorMsg = 'Isi teks atau pilih foto dulu.',
                            );
                            return;
                          }
                          setSheetState(() {
                            saving = true;
                            errorMsg = null;
                          });
                          try {
                            final mediaUrls = <String>[];
                            if (selectedImage != null) {
                              final url = await api.uploadMedia(selectedImage!);
                              if (url.isNotEmpty) mediaUrls.add(url);
                            } else if (existingMediaUrl != null &&
                                existingMediaUrl!.isNotEmpty) {
                              mediaUrls.add(existingMediaUrl!);
                            }

                            if (isEdit) {
                              await api.updatePost(
                                postId: initialPost.id,
                                category: category,
                                visibility: visibility,
                                content: text,
                                mediaUrls: mediaUrls,
                                locationTag: locationController.text.trim(),
                              );
                            } else {
                              await api.createPost(
                                category: category,
                                visibility: visibility,
                                content: text,
                                mediaUrls: mediaUrls,
                                locationTag: locationController.text.trim(),
                              );
                            }
                            if (ctx.mounted) Navigator.pop(ctx, true);
                          } catch (e) {
                            if (ctx.mounted) {
                              setSheetState(() {
                                saving = false;
                                errorMsg = e.toString();
                              });
                            }
                          }
                        },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    child: saving
                        ? SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: sheetPalette.onAccent,
                            ),
                          )
                        : Text(isEdit ? 'Simpan Perubahan' : 'Posting Sekarang'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  contentController.dispose();
  locationController.dispose();
  return result == true;
}
