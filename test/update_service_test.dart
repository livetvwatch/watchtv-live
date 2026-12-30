import 'package:flutter_test/flutter_test.dart';

import 'package:watchtv_live/services/update_service.dart';

void main() {
  group('UpdateService', () {
    test('parses build number and version name from release tags', () {
      expect(UpdateService.parseBuildNumber('build-13'), 13);
      expect(UpdateService.parseBuildNumber('build_104'), 104);
      expect(UpdateService.parseBuildNumber('v1.0.0-build-15'), 15);
      expect(
        UpdateService.parseBuildNumber('v1.2.0',
            releaseName: 'WatchTV v1.2.0 (build 20)'),
        20,
      );
      expect(UpdateService.parseBuildNumber('v1.0.0'), isNull);

      expect(UpdateService.parseVersionName('v1.0.0-build-15'), '1.0.0');
      expect(UpdateService.parseVersionName('v2.1.3'), '2.1.3');
      expect(
        UpdateService.parseVersionName('build-15',
            releaseName: 'WatchTV v1.5.0 (build 15)'),
        '1.5.0',
      );
      expect(UpdateService.parseVersionName('build-13'), isNull);
    });

    test('formats display version cleanly and compares semantic versions', () {
      final release = UpdateService.parseRelease({
        'tag_name': 'v1.2.0',
        'name': 'WatchTV v1.2.0',
        'html_url': 'https://example.com/release',
        'assets': <Map<String, dynamic>>[],
      });
      expect(release, isNotNull);
      expect(release!.versionName, '1.2.0');
      expect(release.buildNumber, isNull);
      expect(release.displayVersion, 'v1.2.0');
      expect(
        UpdateService.isNewer(release, 99, currentVersion: '1.1.9'),
        isTrue,
      );
      expect(
        UpdateService.isNewer(release, 1, currentVersion: '1.2.0'),
        isFalse,
      );
      expect(
        UpdateService.isNewer(release, 1, currentVersion: '1.10.0'),
        isFalse,
      );

      final taggedWithBuild = UpdateService.parseRelease({
        'tag_name': 'v1.0.0-build-15',
        'name': 'WatchTV v1.0.0 (build 15)',
        'html_url': 'https://example.com/release',
        'assets': <Map<String, dynamic>>[],
      });
      expect(taggedWithBuild!.displayVersion, 'v1.0.0');
      expect(taggedWithBuild.buildNumber, 15);
    });

    test('prefers the official APK asset and detects newer builds', () {
      final release = UpdateService.parseRelease({
        'tag_name': 'build-13',
        'name': 'WatchTV build-13',
        'html_url':
            'https://github.com/livetvwatch/watchtv-live/releases/tag/build-13',
        'body': 'Bug fixes',
        'published_at': '2026-12-29T11:10:01Z',
        'assets': [
          {
            'name': 'web-release.zip',
            'browser_download_url': 'https://example.com/web-release.zip',
          },
          {
            'name': 'watchtv_official.apk',
            'browser_download_url': 'https://example.com/watchtv_official.apk',
          },
        ],
      });

      expect(release, isNotNull);
      expect(release!.buildNumber, 13);
      expect(release.apkUrl, 'https://example.com/watchtv_official.apk');
      expect(release.downloadUrl, 'https://example.com/watchtv_official.apk');
      expect(UpdateService.isNewer(release, 12), isTrue);
      expect(UpdateService.isNewer(release, 13), isFalse);
      expect(UpdateService.isNewer(release, 14), isFalse);
    });

    test('falls back to any APK asset or release page', () {
      final withOtherApk = UpdateService.parseRelease({
        'tag_name': 'build-7',
        'name': 'WatchTV build-7',
        'html_url': 'https://example.com/release',
        'assets': [
          {
            'name': 'app-release.apk',
            'browser_download_url': 'https://example.com/app-release.apk',
          },
        ],
      });
      expect(withOtherApk!.apkUrl, 'https://example.com/app-release.apk');

      final noAssets = UpdateService.parseRelease({
        'tag_name': 'build-8',
        'name': 'WatchTV build-8',
        'html_url': 'https://example.com/release',
        'assets': <Map<String, dynamic>>[],
      });
      expect(noAssets!.apkUrl, isNull);
      expect(noAssets.downloadUrl, 'https://example.com/release');
    });

    test('ignores releases without a build tag', () {
      final release = UpdateService.parseRelease({
        'tag_name': 'latest',
        'name': 'Latest',
        'assets': <Map<String, dynamic>>[],
      });
      expect(release, isNotNull);
      expect(release!.buildNumber, isNull);
      expect(UpdateService.isNewer(release, 1), isFalse);
    });
  });
}
