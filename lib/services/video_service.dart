import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:intl/intl.dart';

class VideoService {
  Future<String> saveVideoLocally(String tempPath) async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final videoDir = Directory('${directory.path}/videos');
      
      if (!await videoDir.exists()) {
        await videoDir.create(recursive: true);
      }

      final String timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final String fileName = 'ALIBIS_$timestamp.mp4';
      final String permanentPath = p.join(videoDir.path, fileName);

      await File(tempPath).copy(permanentPath);
      await File(tempPath).delete();

      return permanentPath;
    } catch (e) {
      debugPrint('Erro ao salvar vídeo localmente: $e');
      rethrow;
    }
  }

  Future<List<FileSystemEntity>> getLocalVideos() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final videoDir = Directory('${directory.path}/videos');
      
      if (!await videoDir.exists()) return [];

      final List<FileSystemEntity> files = videoDir.listSync();
      final videoFiles = files.where((file) {
        final path = file.path.toLowerCase();
        return path.endsWith('.mp4') || path.endsWith('.m4a');
      }).toList();

      videoFiles.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
      
      return videoFiles;
    } catch (e) {
      debugPrint('Erro ao listar vídeos: $e');
      return [];
    }
  }

  Future<bool> deleteVideo(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Erro ao deletar vídeo: $e');
      return false;
    }
  }

  Future<void> deleteAllLocalVideos() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final videoDir = Directory('${directory.path}/videos');
      
      if (await videoDir.exists()) {
        final List<FileSystemEntity> files = videoDir.listSync();
        for (var file in files) {
          if (file is File && file.path.endsWith('.mp4')) {
            await file.delete();
          }
        }
      }
    } catch (e) {
      debugPrint('Erro ao deletar todos os vídeos: $e');
      rethrow;
    }
  }
}
