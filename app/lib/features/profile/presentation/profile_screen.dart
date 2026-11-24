import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/di/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/spacing.dart';
import '../../../shared/api_messages.dart';
import '../../../shared/models/user.dart';
import '../../../shared/state/catalog.dart';
import '../../../shared/widgets/app_buttons.dart';
import '../../../shared/widgets/user_avatar.dart';
import '../../auth/domain/session_controller.dart';

/// Account details, the profile photo and the way out of the account.
///
/// The photo is picked from the gallery, scaled down on the device and sent
/// to the backend's file upload; on mock data there is nowhere to keep it,
/// so the button is not offered.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _uploading = false;

  Future<void> _changePhoto() async {
    final XFile? picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      // A profile circle never needs more; keeps the upload well under the
      // template's 5 MB limit.
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;

    setState(() => _uploading = true);
    String message = 'Фото обновлено';
    try {
      await ref
          .read(userRepositoryProvider)
          .setPhoto(
            bytes: await picked.readAsBytes(),
            filename: picked.name,
            mimeType: picked.mimeType ?? _mimeFromName(picked.name),
          );
      final String? userId = ref.read(sessionProvider)?.id;
      ref.invalidate(myProfileProvider);
      if (userId != null) ref.invalidate(driverProvider(userId));
    } catch (error) {
      message = ApiMessages.describe(error);
    }
    if (!mounted) return;
    setState(() => _uploading = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  static String _mimeFromName(String name) {
    final String lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  @override
  Widget build(BuildContext context) {
    final User? user = ref.watch(sessionProvider);
    // Between sign-out and the redirect to /auth there is no user to show.
    if (user == null) return const SizedBox.shrink();

    final AppColors colors = context.colors;
    final String? photoPath = ref.watch(myProfileProvider).value?.avatarUrl;
    final String? photo = photoPath == null
        ? null
        : ref.read(apiClientProvider)?.resolve(photoPath);
    final bool canChangePhoto = ref
        .watch(userRepositoryProvider)
        .supportsPhotos;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            Spacing.screen,
            Spacing.xl,
            Spacing.screen,
            Spacing.xxl,
          ),
          children: <Widget>[
            Text(
              'Профиль',
              style: AppTypography.title.copyWith(color: colors.ink),
            ),
            const SizedBox(height: Spacing.lg),
            Container(
              padding: const EdgeInsets.all(Spacing.xl),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(Radii.card),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      UserAvatar(name: user.name, url: photo, size: 72),
                      if (canChangePhoto) ...<Widget>[
                        const SizedBox(width: Spacing.lg),
                        Expanded(
                          child: _uploading
                              ? Text(
                                  'Загружаем фото…',
                                  style: AppTypography.caption.copyWith(
                                    color: colors.moss,
                                  ),
                                )
                              : AppTextButton(
                                  label: photo == null
                                      ? 'Добавить фото'
                                      : 'Сменить фото',
                                  onPressed: _changePhoto,
                                ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: Spacing.lg),
                  Text(
                    'Имя',
                    style: AppTypography.caption.copyWith(color: colors.moss),
                  ),
                  const SizedBox(height: Spacing.xs),
                  Text(
                    user.name,
                    style: AppTypography.body.copyWith(color: colors.ink),
                  ),
                  const SizedBox(height: Spacing.lg),
                  Text(
                    'Почта',
                    style: AppTypography.caption.copyWith(color: colors.moss),
                  ),
                  const SizedBox(height: Spacing.xs),
                  Text(
                    user.email,
                    style: AppTypography.body.copyWith(color: colors.ink),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Spacing.block),
            DangerButton(
              label: 'Выйти',
              onPressed: () => ref.read(sessionProvider.notifier).signOut(),
            ),
          ],
        ),
      ),
    );
  }
}
