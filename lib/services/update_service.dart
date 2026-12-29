import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/app_helpers.dart';

/// Information about a published GitHub release.
class AppUpdate {
  final String tagName;
  final String releaseName;
  final int? buildNumber;
  final String releaseUrl;
  final String? apkUrl;
  final String notes;
  final DateTime? publishedAt;

  const AppUpdate({
    required this.tagName,
    required this.releaseName,
    required this.buildNumber,
    required this.releaseUrl,
    required this.apkUrl,
    required this.notes,
    required this.publishedAt,
  });

  String get downloadUrl => apkUrl ?? releaseUrl;
}

class UpdateCheckResult {
  final AppUpdate? update;
  final int currentBuild;
  final String currentVersion;

  const UpdateCheckResult({
    required this.update,
    required this.currentBuild,
    required this.currentVersion,
  });

  bool get hasUpdate => update != null;
}

class UpdateService {
  static const String _repository = 'livetvwatch/watchtv-live';
  static const String _skippedTagKey = 'watchtv_skipped_update_tag';

  /// Store update checks are only meaningful on Android APK installs.
  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Extracts the build number from a release tag such as `build-13`.
  static int? parseBuildNumber(String tagName) {
    final match = RegExp(r'build[-_\s]*(\d+)', caseSensitive: false)
        .firstMatch(tagName.trim());
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  /// Parses a GitHub release payload into an [AppUpdate].
  static AppUpdate? parseRelease(Map<String, dynamic> json) {
    final tag = (json['tag_name'] ?? '').toString().trim();
    if (tag.isEmpty) return null;

    final assets = (json['assets'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    Map<String, dynamic>? apkAsset;
    for (final asset in assets) {
      final name = (asset['name'] ?? '').toString().toLowerCase();
      if (name == 'watchtv_official.apk') {
        apkAsset = asset;
        break;
      }
      if (apkAsset == null && name.endsWith('.apk')) {
        apkAsset = asset;
      }
    }

    final publishedRaw = json['published_at']?.toString();
    return AppUpdate(
      tagName: tag,
      releaseName: (json['name'] ?? tag).toString(),
      buildNumber: parseBuildNumber(tag),
      releaseUrl: (json['html_url'] ?? '').toString(),
      apkUrl: apkAsset?['browser_download_url']?.toString(),
      notes: (json['body'] ?? '').toString().trim(),
      publishedAt: publishedRaw == null ? null : DateTime.tryParse(publishedRaw),
    );
  }

  /// Whether [release] should be offered to someone running [currentBuild].
  static bool isNewer(AppUpdate release, int currentBuild) {
    final latest = release.buildNumber;
    if (latest == null) return false;
    return latest > currentBuild;
  }

  static Future<AppUpdate?> fetchLatestRelease({http.Client? client}) async {
    final ownedClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient.get(
        Uri.parse('https://api.github.com/repos/$_repository/releases/latest'),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'WatchTV-Live',
        },
      ).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;
      return parseRelease(decoded);
    } finally {
      if (ownedClient) httpClient.close();
    }
  }

  static Future<int> currentBuildNumber() async {
    final info = await PackageInfo.fromPlatform();
    final digits = info.buildNumber.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  static Future<String> currentVersionName() async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  }

  /// Returns an available update, or `null` when the app is up to date.
  static Future<UpdateCheckResult> checkForUpdate({
    http.Client? client,
  }) async {
    final currentBuild = await currentBuildNumber();
    final currentVersion = await currentVersionName();
    final release = await fetchLatestRelease(client: client);
    if (release == null || !isNewer(release, currentBuild)) {
      return UpdateCheckResult(
        update: null,
        currentBuild: currentBuild,
        currentVersion: currentVersion,
      );
    }
    return UpdateCheckResult(
      update: release,
      currentBuild: currentBuild,
      currentVersion: currentVersion,
    );
  }

  /// Checks on startup and prompts for an update once per release.
  static Future<void> checkAndPromptOnStartup(
    BuildContext context, {
    required bool isBangla,
  }) async {
    if (!isSupported) return;
    try {
      final result = await checkForUpdate();
      final update = result.update;
      if (update == null || !context.mounted) return;

      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_skippedTagKey) == update.tagName) return;
      if (!context.mounted) return;

      await showUpdateDialog(
        context,
        update: update,
        currentBuild: result.currentBuild,
        isBangla: isBangla,
        onSkip: () => prefs.setString(_skippedTagKey, update.tagName),
      );
    } catch (_) {
      // Automatic checks are best-effort; never interrupt playback/startup.
    }
  }

  /// Fetches the latest release for a manual check from Settings.
  static Future<UpdateCheckResult> checkManually() => checkForUpdate();
}

Future<void> showUpdateDialog(
  BuildContext context, {
  required AppUpdate update,
  required int currentBuild,
  required bool isBangla,
  Future<void> Function()? onSkip,
}) {
  final isBn = isBangla;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      final latestLabel = update.buildNumber == null
          ? update.tagName
          : 'build ${update.buildNumber}';
      final notes = update.notes
          .split('\n')
          .where((line) => line.trim().isNotEmpty)
          .take(6)
          .join('\n');

      Future<void> openDownload() async {
        final url = Uri.tryParse(update.downloadUrl);
        if (url == null) return;
        final opened = await launchUrl(url, mode: LaunchMode.externalApplication);
        if (!opened && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isBn
                    ? 'ডাউনলোড লিংক খোলা যায়নি।'
                    : 'Could not open the download link.',
              ),
            ),
          );
        }
      }

      return AlertDialog(
        backgroundColor: const Color(0xFF141D30),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
        actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.system_update_rounded,
                color: AppColors.accent,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                isBn ? 'নতুন আপডেট পাওয়া গেছে' : 'Update Available',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isBn
                    ? 'WatchTV $latestLabel এখন পাওয়া যাচ্ছে।'
                    : 'WatchTV $latestLabel is now available.',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isBn
                    ? 'আপনার বর্তমান ভার্সন: build $currentBuild'
                    : 'Your current build: $currentBuild',
                style: const TextStyle(color: Colors.white60, fontSize: 12.5),
              ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Text(
                    notes,
                    maxLines: 6,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                isBn
                    ? 'আপডেট করতে APK ডাউনলোড করে ইনস্টল করুন।'
                    : 'Download the APK and install it to update.',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await onSkip?.call();
            },
            child: Text(
              isBn ? 'পরে' : 'Later',
              style: const TextStyle(color: Colors.white60),
            ),
          ),
          FilledButton.icon(
            onPressed: openDownload,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(isBn ? 'আপডেট করুন' : 'Update Now'),
          ),
        ],
      );
    },
  );
}
