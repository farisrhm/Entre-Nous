import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/application/providers.dart';
import '../../../core/data/private_photos.dart';
import '../../../core/data/supabase_wedding_repository.dart';

enum HomeSpot { hero, bottom }

/// Photos chosen by the couple. A missing spot keeps the built-in daily photos.
final homePhotosProvider = NotifierProvider<HomePhotos, Map<HomeSpot, String>>(
  HomePhotos.new,
);

class HomePhotosUnavailable implements Exception {}

class HomePhotos extends Notifier<Map<HomeSpot, String>> {
  static const _timeout = Duration(seconds: 10);
  SupabaseWeddingRepository? _repository;
  int _revision = 0;

  SharedPreferences get _prefs => ref.read(preferencesProvider);
  String _key(HomeSpot spot) =>
      'home-photo.v1.${_repository?.client.auth.currentUser?.id}.${spot.name}';

  @override
  Map<HomeSpot, String> build() {
    ref.watch(authRevisionProvider);
    final repository = ref.watch(repositoryProvider);
    _repository = repository is SupabaseWeddingRepository ? repository : null;
    _revision++;
    if (_repository == null) return const {};
    unawaited(Future.microtask(refresh));
    // Known at once, so the built-in photo never flashes at launch.
    return {
      for (final spot in HomeSpot.values) spot: ?_prefs.getString(_key(spot)),
    };
  }

  /// Keeps the last known photos when offline or before the migration.
  Future<void> refresh() async {
    final repository = _repository;
    if (repository == null || !repository.hasSession) return;
    final revision = _revision;
    try {
      final rows = await repository.client
          .from('home_photos')
          .select('spot,photo')
          .retry(enabled: false)
          .timeout(_timeout);
      // A photo changed meanwhile: this answer is already outdated.
      if (!ref.mounted || revision != _revision) return;
      final photos = {
        for (final row in rows)
          for (final spot in HomeSpot.values)
            if (spot.name == row['spot']) spot: row['photo'] as String,
      };
      for (final spot in HomeSpot.values) {
        if (photos[spot] != state[spot]) await _remember(spot, photos[spot]);
      }
      if (ref.mounted && revision == _revision) state = photos;
    } catch (_) {
      // The next refresh tries again.
    }
  }

  Future<void> replace(HomeSpot spot, Uint8List bytes) async {
    final photo = await _repository!
        .uploadPhoto(bytes, PrivatePhotos.mimeOf(bytes))
        .timeout(const Duration(minutes: 2));
    await _set(spot, photo);
  }

  Future<void> reset(HomeSpot spot) => _set(spot, null);

  Future<void> _set(HomeSpot spot, String? photo) async {
    try {
      await _repository!.client
          .rpc<void>(
            'set_home_photo',
            params: {'p_spot': spot.name, 'p_photo': photo},
          )
          .timeout(_timeout);
    } on PostgrestException catch (e) {
      // The app may be installed before the migration is applied.
      if (e.code == 'PGRST202') throw HomePhotosUnavailable();
      rethrow;
    }
    if (!ref.mounted) return;
    _revision++;
    state = {
      for (final other in state.entries)
        if (other.key != spot) other.key: other.value,
      spot: ?photo,
    };
    await _remember(spot, photo);
  }

  Future<void> _remember(HomeSpot spot, String? photo) => photo == null
      ? _prefs.remove(_key(spot))
      : _prefs.setString(_key(spot), photo);
}

/// Null when the person cancels.
final homePhotoPickerProvider = Provider<Future<Uint8List?> Function()>(
  (ref) => () async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2400,
      maxHeight: 2400,
      imageQuality: 90,
      requestFullMetadata: false,
    );
    return file?.readAsBytes();
  },
);

/// Full-size photo, kept in the app's private folder for offline launches.
final homePhotoBytesProvider = FutureProvider.autoDispose
    .family<Uint8List, String>((ref, source) async {
      ref.watch(authRevisionProvider);
      final repository = ref.watch(repositoryProvider);
      if (repository is! PrivatePhotoRepository) {
        throw StateError('Stockage privé indisponible.');
      }
      final file = await ref.watch(homePhotoFileProvider)(source);
      if (file != null && await file.exists()) return file.readAsBytes();
      final bytes = await (repository as PrivatePhotoRepository).downloadPhoto(
        source,
      );
      if (file != null) {
        try {
          // Renamed once complete: an interrupted write is never read back.
          final part = File('${file.path}.part');
          await part.writeAsBytes(bytes, flush: true);
          await part.rename(file.path);
        } on FileSystemException {
          // Without a saved copy, the photo is simply downloaded next time.
        }
      }
      return bytes;
    });

final homePhotoFileProvider = Provider<Future<File?> Function(String)>(
  (ref) => (source) async {
    final name = PrivatePhotos.path(source).replaceAll('/', '_');
    try {
      final root = await getApplicationSupportDirectory();
      final directory = await Directory(
        '${root.path}/home-photos',
      ).create(recursive: true);
      return File('${directory.path}/$name');
    } catch (_) {
      return null;
    }
  },
);
