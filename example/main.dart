import 'package:omnivideo_sdk/omnivideo_sdk.dart';

Future<void> main() async {
  // Reads OMNIVIDEO_API_KEY from the environment.
  // Sign in at https://omnivideo.net/ to issue one.
  final client = OmniVideo();

  final task = await client.run(
    modelId: 'seedance-2',
    prompt: 'a serene zen garden at sunrise, ultra detailed',
    aspectRatio: '16:9',
  );

  print(task.outputUrl);
  client.close();
}
