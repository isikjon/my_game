import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:svoya_igra/models/game_state.dart';
import 'package:svoya_igra/screens/live_game_screen.dart';
import 'package:svoya_igra/state/providers.dart';
import 'package:svoya_igra/state/socket_service.dart';

class _Socket extends SocketService {
  AckHandler? pendingPenalty;
  int skips = 0;
  bool failSkip = false;

  @override
  bool get isConnected => true;

  @override
  void refreshState() {}

  @override
  void penalizeTeam({
    required String code,
    required int teamId,
    AckHandler? ack,
  }) {
    pendingPenalty = ack;
  }

  @override
  void skipQuestion(String code, {AckHandler? ack}) {
    skips++;
    ack?.call(failSkip ? {'error': 'Нет связи'} : {'ok': true});
  }
}

const _state = GameState(
  phase: GamePhase.result,
  gameCode: '1234',
  role: PlayerRole.host,
  teams: [
    TeamState(id: 1, name: 'Первая', score: 0),
    TeamState(id: 2, name: 'Последняя', score: 0),
  ],
  rounds: [LiveRoundState(name: 'Раунд', timeSeconds: 60, topics: [])],
  currentRound: 0,
  activeQuestion: ActiveQuestion(
    questionId: 1,
    questionText: 'Вопрос',
    score: 500,
    type: 'normal',
    roundIdx: 0,
    topicIdx: 0,
    scoreIdx: 0,
  ),
  timerSeconds: 0,
  revealedAnswer: 'Ответ',
  usedQuestionIds: {},
);

Future<_Socket> _showLastTeam(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final socket = _Socket();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        socketServiceProvider.overrideWithValue(socket),
        createGameOverride(socket: socket, initialState: _state),
      ],
      child: const MaterialApp(home: LiveGameScreen(gameCode: '1234')),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Не отвечала'));
  await tester.pumpAndSettle();
  expect(find.text('Отвечает: Последняя'), findsOneWidget);
  return socket;
}

void main() {
  testWidgets('failed question close can be retried after a saved penalty', (
    tester,
  ) async {
    final socket = await _showLastTeam(tester);
    socket.failSkip = true;
    await tester.tap(find.text('Неправильно -500'));
    await tester.pump();
    socket.pendingPenalty!({'ok': true});
    await tester.pumpAndSettle();
    expect(socket.skips, 1);
    expect(find.text('Повторить завершение вопроса'), findsOneWidget);
    socket.failSkip = false;
    await tester.tap(find.text('Повторить завершение вопроса'));
    await tester.pumpAndSettle();
    expect(socket.skips, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    socket.dispose();
  });

  testWidgets(
    'last wrong answer waits for saved penalty before closing question',
    (tester) async {
      final socket = await _showLastTeam(tester);
      await tester.tap(find.text('Неправильно -500'));
      await tester.pump();
      expect(socket.pendingPenalty, isNotNull);
      expect(socket.skips, 0);
      socket.pendingPenalty!({'ok': true});
      await tester.pump();
      expect(socket.skips, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      socket.dispose();
    },
  );

  testWidgets('failed penalty keeps the same team available for retry', (
    tester,
  ) async {
    final socket = await _showLastTeam(tester);
    await tester.tap(find.text('Неправильно -500'));
    await tester.pump();
    socket.pendingPenalty!({'error': 'Нет связи'});
    await tester.pump();
    expect(socket.skips, 0);
    expect(find.text('Отвечает: Последняя'), findsOneWidget);
    expect(find.text('Сохраняем счёт…'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    socket.dispose();
  });
}
