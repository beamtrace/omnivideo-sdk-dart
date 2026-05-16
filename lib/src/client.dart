import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Default base URL for the Omni Video API.
const String defaultBaseUrl = 'https://omnivideo.net/api/v1';

/// Numeric task-status constants returned by the Omni Video API.
abstract class TaskStatus {
  static const int queued = 1;
  static const int running = 2;
  static const int success = 3;
  static const int failed = 4;
}

/// State of a generation job.
class Task {
  final String taskId;
  final int taskStatus;
  final String? imageUrl;
  final String? videoUrl;
  final int? credits;
  final String? msg;
  final Map<String, dynamic> raw;

  Task({
    required this.taskId,
    required this.taskStatus,
    this.imageUrl,
    this.videoUrl,
    this.credits,
    this.msg,
    required this.raw,
  });

  /// True when the task has reached a terminal state.
  bool get isDone =>
      taskStatus == TaskStatus.success || taskStatus == TaskStatus.failed;

  /// Returns `videoUrl` if present, else `imageUrl`.
  String? get outputUrl => videoUrl ?? imageUrl;

  factory Task.fromJson(Map<String, dynamic> json) => Task(
        taskId: (json['task_id'] ?? '').toString(),
        taskStatus: (json['task_status'] as int?) ?? TaskStatus.queued,
        imageUrl: json['image_url'] as String?,
        videoUrl: json['video_url'] as String?,
        credits: (json['credits'] as num?)?.toInt(),
        msg: json['msg'] as String?,
        raw: json,
      );
}

/// SDK exception type.
class OmniVideoException implements Exception {
  final String message;
  final int? code;
  final int? status;

  OmniVideoException(this.message, {this.code, this.status});

  @override
  String toString() {
    final buf = StringBuffer('OmniVideoException: $message');
    if (status != null) buf.write(' (status=$status)');
    if (code != null) buf.write(' (code=$code)');
    return buf.toString();
  }
}

/// Client for the Omni Video API (<https://omnivideo.net/>).
class OmniVideo {
  final String apiKey;
  final String baseUrl;
  final Duration timeout;
  final http.Client _httpClient;
  final bool _ownsClient;

  OmniVideo({
    String? apiKey,
    String? baseUrl,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 60),
  })  : apiKey = _resolveKey(apiKey),
        baseUrl = (baseUrl ?? defaultBaseUrl).replaceAll(RegExp(r'/+$'), ''),
        _httpClient = httpClient ?? http.Client(),
        _ownsClient = httpClient == null;

  static String _resolveKey(String? key) {
    final k = (key ?? '').isNotEmpty
        ? key!
        : (Platform.environment['OMNIVIDEO_API_KEY'] ?? '');
    if (k.isEmpty) {
      throw OmniVideoException(
        'Missing API key. Pass apiKey: or set OMNIVIDEO_API_KEY. Get one at https://omnivideo.net/',
      );
    }
    return k;
  }

  /// Submit a generation job.
  Future<Task> createTask({
    required String modelId,
    required String prompt,
    List<String>? imageUrls,
    String? aspectRatio,
    Map<String, dynamic>? extra,
  }) async {
    final body = <String, dynamic>{
      'model_id': modelId,
      'prompt': prompt,
      if (imageUrls != null) 'image_urls': imageUrls,
      if (aspectRatio != null) 'aspect_ratio': aspectRatio,
      if (extra != null) ...extra,
    };
    final payload = await _request('POST', '/tasks/create', body: body);
    return Task.fromJson(payload);
  }

  /// Fetch the current state of a task.
  Future<Task> getTask(String taskId) async {
    final payload =
        await _request('GET', '/tasks/${Uri.encodeComponent(taskId)}');
    return Task.fromJson(payload);
  }

  /// Create a task and poll until it reaches a terminal state.
  Future<Task> run({
    required String modelId,
    required String prompt,
    List<String>? imageUrls,
    String? aspectRatio,
    Duration pollInterval = const Duration(seconds: 3),
    Duration maxWait = const Duration(minutes: 10),
  }) async {
    var task = await createTask(
      modelId: modelId,
      prompt: prompt,
      imageUrls: imageUrls,
      aspectRatio: aspectRatio,
    );
    final deadline = DateTime.now().add(maxWait);
    while (!task.isDone) {
      if (DateTime.now().isAfter(deadline)) {
        throw OmniVideoException(
          'Task ${task.taskId} did not finish within $maxWait',
          code: task.taskStatus,
        );
      }
      await Future<void>.delayed(pollInterval);
      task = await getTask(task.taskId);
    }
    if (task.taskStatus == TaskStatus.failed) {
      throw OmniVideoException(
        task.msg ?? 'Task ${task.taskId} failed',
        code: TaskStatus.failed,
      );
    }
    return task;
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final headers = <String, String>{
      'Authorization': 'Bearer $apiKey',
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
    };

    final http.Response response;
    if (method == 'GET') {
      response = await _httpClient.get(uri, headers: headers).timeout(timeout);
    } else {
      response = await _httpClient
          .post(uri, headers: headers, body: jsonEncode(body))
          .timeout(timeout);
    }

    if (response.statusCode == 401) {
      throw OmniVideoException(
        'Unauthorized — check your OMNIVIDEO_API_KEY (https://omnivideo.net/).',
        status: 401,
      );
    }

    Map<String, dynamic> payload;
    try {
      payload = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw OmniVideoException(
        'Invalid JSON from $uri: ${response.body.substring(0, response.body.length > 200 ? 200 : response.body.length)}',
        status: response.statusCode,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw OmniVideoException(
        (payload['msg'] as String?) ?? 'HTTP ${response.statusCode}',
        code: (payload['code'] as num?)?.toInt(),
        status: response.statusCode,
      );
    }
    final code = payload['code'];
    if (code != null && code != 200) {
      throw OmniVideoException(
        (payload['msg'] as String?) ?? 'Business error',
        code: (code as num).toInt(),
      );
    }
    return payload;
  }

  /// Release the underlying HTTP client (only if the client owns it).
  void close() {
    if (_ownsClient) _httpClient.close();
  }
}
