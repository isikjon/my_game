import 'package:flutter_test/flutter_test.dart';
import 'package:svoya_igra/models/game_state.dart';

void main() {
  final game = <String, dynamic>{
    'status': 'playing',
    'current_round': 0,
    'teams': [
      {'id': 1, 'name': 'Команда', 'score': -500},
    ],
    'rounds': [
      {
        'name': 'Раунд',
        'time_seconds': 60,
        'topics': [
          {
            'name': 'Тема',
            'questions': [
              {'id': 11, 'score': 500, 'is_used': 1},
              {'id': 12, 'score': 1000, 'is_used': 0},
            ],
          },
        ],
      },
    ],
  };

  test(
    'reconnect restores used questions, negative score and current timer',
    () {
      final state = GameState.fromServerSnapshot(
        gameCode: '1234',
        role: PlayerRole.host,
        game: game,
        liveState: {
          'phase': 'question',
          'activeQuestion': {
            'questionId': 12,
            'questionText': 'Вопрос',
            'score': 1000,
            'type': 'cat',
            'roundIdx': 0,
            'topicIdx': 0,
            'scoreIdx': 1,
            'timerSeconds': 17,
          },
          'catRevealed': true,
        },
      );
      expect(state.phase, GamePhase.question);
      expect(state.usedQuestionIds, {11});
      expect(state.teams.single.score, -500);
      expect(state.timerSeconds, 17);
      expect(state.catRevealed, isTrue);
      expect(state.activeQuestion?.questionId, 12);
    },
  );

  test('finished snapshot shows final scores without an active question', () {
    final state = GameState.fromServerSnapshot(
      gameCode: '1234',
      role: PlayerRole.player,
      game: {...game, 'status': 'finished'},
    );
    expect(state.phase, GamePhase.gameOver);
    expect(state.teams.single.score, -500);
    expect(state.activeQuestion, isNull);
    expect(state.timerSeconds, 0);
  });
}
