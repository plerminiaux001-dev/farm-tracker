import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

class UpdateInfo {
  const UpdateInfo({
    required this.currentBuild,
    required this.latestBuild,
    required this.apkUrl,
    required this.hasUpdate,
  });

  final int currentBuild;
  final int latestBuild;
  final String apkUrl;
  final bool hasUpdate;
}

/// Checks GitHub Releases (`latest-apk`) for newer APK builds and opens the download URL.
class UpdateService {
  static const int currentBuild =
      int.fromEnvironment('APP_BUILD_NUMBER', defaultValue: 0);

  static const String versionJsonUrl =
      'https://github.com/plerminiaux001-dev/farm-tracker/releases/download/latest-apk/version.json';

  static const String fallbackApkUrl =
      'https://github.com/plerminiaux001-dev/farm-tracker/releases/download/latest-apk/LOV-FARMS-Tracker.apk';

  static const MethodChannel _launcherChannel =
      MethodChannel('com.lovfarms.farm_tracker/launcher');

  static Future<UpdateInfo> checkForUpdate({
    http.Client? client,
    int? overrideCurrentBuild,
  }) async {
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient.get(Uri.parse(versionJsonUrl));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('HTTP ${response.statusCode} checking for updates');
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final rawBuild = decoded['build'];
      final latestBuild = rawBuild is num
          ? rawBuild.toInt()
          : int.tryParse(rawBuild?.toString() ?? '') ?? 0;
      final apkUrl = (decoded['apkUrl'] ?? fallbackApkUrl).toString().trim();
      final effectiveCurrent = overrideCurrentBuild ?? currentBuild;

      return UpdateInfo(
        currentBuild: effectiveCurrent,
        latestBuild: latestBuild,
        apkUrl: apkUrl.isEmpty ? fallbackApkUrl : apkUrl,
        hasUpdate: effectiveCurrent > 0 && latestBuild > effectiveCurrent,
      );
    } finally {
      if (client == null) {
        httpClient.close();
      }
    }
  }

  static Future<bool> openDownloadUrl(String url) async {
    try {
      final launched =
          await _launcherChannel.invokeMethod<bool>('openUrl', {'url': url});
      return launched ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> showUpdateDialog(
    BuildContext context,
    UpdateInfo info,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Update Available'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'A newer version of LOV FARMS Tracker (build #${info.latestBuild}) is ready to download.',
            ),
            const SizedBox(height: 10),
            SelectableText(
              info.apkUrl,
              style: Theme.of(dialogContext).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Later'),
          ),
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: info.apkUrl));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Download link copied')),
              );
            },
            child: const Text('Copy Link'),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              final opened = await openDownloadUrl(info.apkUrl);
              if (!opened && context.mounted) {
                await Clipboard.setData(ClipboardData(text: info.apkUrl));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Could not open browser — link copied'),
                  ),
                );
              }
            },
            icon: const Icon(Icons.download_outlined, size: 18),
            label: const Text('Download APK'),
          ),
        ],
      ),
    );
  }
}
