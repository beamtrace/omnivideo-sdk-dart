import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omnivideo_sdk/omnivideo_sdk.dart';
import 'package:test/test.dart';

http.Client mockClient(List<Map<String, dynamic>> responses) {
  var i = 0;
  return MockClient((request) async {
    if (i >= responses.length) {
      throw StateError('unexpected extra request: ${request.method} ${request.url}');
    }
    final r = responses[i++];
    return http.Response(
      jsonEncode(r['body']),
      (r['status'] as int?) ?? 200,
      headers: {'content-type': 'application/json'},
    );
  });
}

void main() {
  test('createTask returns task_id', () async {
    final client = OmniVideo(
      apiKey: 'sk-test',
      httpClient: mockClient([
        {'body': {'code': 200, 'task_id': 'abc', 'task_status': 1}}
      ]),
    );
    final task = await client.createTask(modelId: 'gpt-image-2', prompt: 'x');
    expect(task.taskId, 'abc');
    expect(task.taskStatus, TaskStatus.queued);
  });

  test('missing api key throws', () {
    expect(
      () => OmniVideo(apiKey: ''),
      throwsA(isA<OmniVideoException>()),
    );
  });

  test('run polls to success', () async {
    final client = OmniVideo(
      apiKey: 'sk-test',
      httpClient: mockClient([
        {'body': {'code': 200, 'task_id': 't1', 'task_status': 1}},
        {'body': {'code': 200, 'task_id': 't1', 'task_status': 2}},
        {'body': {'code': 200, 'task_id': 't1', 'task_status': 3, 'image_url': 'https://x/y.png'}},
      ]),
    );
    final task = await client.run(
      modelId: 'gpt-image-2',
      prompt: 'x',
      pollInterval: Duration.zero,
    );
    expect(task.taskStatus, TaskStatus.success);
    expect(task.outputUrl, 'https://x/y.png');
  });

  test('business error raised', () async {
    final client = OmniVideo(
      apiKey: 'sk-test',
      httpClient: mockClient([
        {'body': {'code': 0, 'msg': 'insufficient credits'}}
      ]),
    );
    expect(
      () => client.createTask(modelId: 'gpt-image-2', prompt: 'x'),
      throwsA(predicate((e) =>
          e is OmniVideoException && e.message.contains('insufficient credits'))),
    );
  });
}
