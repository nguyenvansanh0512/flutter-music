import 'package:flutter_test/flutter_test.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'global_player_test.dart' as fixture;

void main() {
  test('queue projection microbenchmark preserves duplicate entries and order',
      () async {
    final cubit = SongPlayerCubit();
    for (var i = 0; i < 300; i++) {
      cubit.addToQueue(i.isEven ? fixture.a : fixture.b);
    }
    final original = cubit.queue;
    expect(original.length, 300);
    expect(original.map((e) => e.id).toSet().length, 300);
    expect(original.take(4).map((e) => e.song.songId), ['a', 'b', 'a', 'b']);
    for (var i = 0; i < 50; i++) {
      cubit.queue;
    }
    final samples = <int>[];
    var checksum = 0;
    for (var round = 0; round < 5; round++) {
      final watch = Stopwatch()..start();
      for (var i = 0; i < 300; i++) {
        checksum += cubit.queue.length;
      }
      watch.stop();
      samples.add(watch.elapsedMicroseconds);
    }
    samples.sort();
    expect(checksum, 450000);
    expect(() => cubit.queue.clear(), throwsUnsupportedError);
    // VM microbenchmark only, not browser frame/startup measurement.
    // ignore: avoid_print
    print('QUEUE_BENCH entries=300 reads=300 rounds=5 median_us=${samples[2]}');
    await cubit.close();
  });
}
