import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';

import 'theme.dart';

/// Save a completed download to the phone: Photos gallery via gal
/// (requests add-only permission), or the system share sheet
/// (Files/AirDrop/etc.) via share_plus. Both report honestly.
abstract final class SaveToPhone {
  static Future<void> toPhotos(BuildContext context, File file) async {
    try {
      if (!await file.exists()) {
        if (context.mounted) toast(context, 'File missing', aboveDock: true);
        return;
      }
      var access = await Gal.hasAccess(toAlbum: false);
      if (!access) access = await Gal.requestAccess(toAlbum: false);
      if (!access) {
        if (context.mounted) {
          toast(context, 'Photos permission denied', aboveDock: true);
        }
        return;
      }
      await Gal.putVideo(file.path);
      if (context.mounted) toast(context, 'Saved to Photos', aboveDock: true);
    } on GalException catch (e) {
      if (context.mounted) {
        toast(context, 'Could not save: ${e.type.message}', aboveDock: true);
      }
    } catch (_) {
      if (context.mounted) {
        toast(context, 'Could not save to Photos', aboveDock: true);
      }
    }
  }

  static Future<void> share(
      BuildContext context, File file, String title) async {
    try {
      if (!await file.exists()) {
        if (context.mounted) toast(context, 'File missing', aboveDock: true);
        return;
      }
      final box = context.findRenderObject() as RenderBox?;
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'video/mp4')],
        subject: title,
        sharePositionOrigin:
            box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (_) {
      if (context.mounted) toast(context, 'Could not share', aboveDock: true);
    }
  }
}
