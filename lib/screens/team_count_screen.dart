import 'package:flutter/material.dart';
import '../models/game_model.dart';
import '../models/game_state.dart';
import '../services/game_api_service.dart';
import '../services/session_service.dart';
import '../widgets/add_team_dialog.dart';
import 'host_lobby_screen.dart';

class TeamCountScreen extends StatefulWidget {
  final GameModel game;
  final String? gameCode;

  const TeamCountScreen({super.key, required this.game, this.gameCode});

  @override
  State<TeamCountScreen> createState() => _TeamCountScreenState();
}

class _TeamCountScreenState extends State<TeamCountScreen> {
  final List<String> _teams = [];
  List<String> _existingTeamNames = [];
  bool _isSaving = false;
  bool _loadedGameTeams = false;

  @override
  void initState() {
    super.initState();
    _loadExistingTeams();
  }

  Future<void> _loadExistingTeams() async {
    final api = GameApiService();
    try {
      final names = await api.listTeams();
      final currentTeams = !_loadedGameTeams && widget.gameCode != null
          ? await api.listTeamsForGame(widget.gameCode!)
          : <TeamState>[];
      if (!mounted) return;
      setState(() {
        _existingTeamNames = names;
        if (!_loadedGameTeams && _teams.isEmpty) {
          _teams.addAll(currentTeams.map((team) => team.name));
        }
        _loadedGameTeams = true;
      });
    } catch (e) {
      debugPrint('[TeamCountScreen] Failed to load existing teams: $e');
    } finally {
      api.close();
    }
  }

  void _addTeam() async {
    final name = await showAddTeamDialog(context);
    if (name != null && name.trim().isNotEmpty) await _saveTeam(name.trim());
  }

  Future<void> _saveTeam(String name) async {
    final api = GameApiService();
    try {
      await api.saveTeamName(name);
      if (!mounted) return;
      setState(() {
        if (!_teams.contains(name)) _teams.add(name);
      });
      await _loadExistingTeams();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Команда «$name» не сохранена. Проверьте соединение.'),
          action: SnackBarAction(
            label: 'Повторить',
            onPressed: () => _saveTeam(name),
          ),
        ),
      );
    } finally {
      api.close();
    }
  }

  void _removeTeam(int index) {
    setState(() => _teams.removeAt(index));
  }

  void _toggleExistingTeam(String name) {
    setState(() {
      if (_teams.contains(name)) {
        _teams.remove(name);
      } else {
        _teams.add(name);
      }
    });
  }

  Future<void> _onContinue() async {
    if (_isSaving) return;
    if (_teams.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Нужно минимум 2 команды'),
          backgroundColor: Color(0xFF863C15),
        ),
      );
      return;
    }

    final code = widget.gameCode;
    if (code == null || code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Игра ещё не сохранена. Вернитесь к настройкам игры.'),
        ),
      );
      return;
    }
    setState(() => _isSaving = true);
    {
      final api = GameApiService();
      try {
        // Fetch current teams to avoid duplicates
        final existingTeams = await api.listTeamsForGame(code);
        for (final team in existingTeams) {
          if (!_teams.contains(team.name)) await api.removeTeam(team.id);
        }
        final existingNames = existingTeams.map((t) => t.name).toSet();

        final teamsToAdd = _teams
            .where((n) => !existingNames.contains(n))
            .toList();
        if (teamsToAdd.isNotEmpty) {
          await api.addTeamsBulk(code, teamsToAdd);
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Не удалось сохранить команды. Проверьте соединение и повторите.',
              ),
            ),
          );
          setState(() => _isSaving = false);
        }
        return;
      } finally {
        api.close();
      }
    }

    if (!mounted) return;

    // Convert GameModel rounds → LiveRoundState for real-time layer
    final liveRounds = widget.game.rounds
        .map(
          (r) => LiveRoundState(
            name: r.name,
            timeSeconds: r.timeSeconds,
            topics: r.topics
                .map((t) => LiveTopicState(name: t.name, questionIds: const []))
                .toList(),
          ),
        )
        .toList();

    SessionService.save(
      GameSession(screen: 'host_lobby', gameCode: widget.gameCode),
    );
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => HostLobbyScreen(
          gameCode: widget.gameCode ?? '',
          teamNames: List.of(_teams),
          rounds: liveRounds,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/bg.webp'),
            fit: BoxFit.cover,
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 60,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(left: 4, bottom: 28),
                      child: Text(
                        'Количество команд',
                        style: TextStyle(
                          color: Color(0xFF3A1800),
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.6,
                          height: 1.0,
                        ),
                      ),
                    ),
                    // Teams row
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ...List.generate(
                            _teams.length,
                            (i) => Padding(
                              padding: const EdgeInsets.only(right: 20),
                              child: Stack(
                                children: [
                                  _TeamCard(name: _teams[i]),
                                  Positioned(
                                    top: 0,
                                    right: 0,
                                    child: GestureDetector(
                                      onTap: () => _removeTeam(i),
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: const BoxDecoration(
                                          color: Color(0xFF863C15),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.close,
                                          color: Colors.white,
                                          size: 16,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // Add button
                          _AddTeamButton(onTap: _addTeam),
                        ],
                      ),
                    ),
                    if (_existingTeamNames.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      const Text(
                        'Выбрать из ранее созданных:',
                        style: TextStyle(
                          color: Color(0xFF9C532C),
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 44,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _existingTeamNames.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (context, i) {
                            final name = _existingTeamNames[i];
                            final isSelected = _teams.contains(name);
                            return GestureDetector(
                              onTap: () => _toggleExistingTeam(name),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? const Color(0xFF863C15)
                                      : const Color(0xFFFFF1E4),
                                  borderRadius: BorderRadius.circular(50),
                                  border: isSelected
                                      ? null
                                      : Border.all(
                                          color: const Color(0xFF863C15),
                                          width: 1.5,
                                        ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  name,
                                  style: TextStyle(
                                    color: isSelected
                                        ? Colors.white
                                        : const Color(0xFF3A1800),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 40),
                    // Continue button
                    GestureDetector(
                      onTap: _onContinue,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 20,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFFA35A33), Color(0xFF863C15)],
                          ),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: const Center(
                          child: Text(
                            'Продолжить',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.5,
                              height: 1.0,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 16,
                top: 16,
                child: GestureDetector(
                  onTap: () {
                    SessionService.save(
                      const GameSession(screen: 'host_setup'),
                    );
                    Navigator.pop(context);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF863C15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.arrow_back,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Team card ───────────────────────────────────────────────────────────────

class _TeamCard extends StatelessWidget {
  final String name;

  const _TeamCard({required this.name});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 140,
          height: 140,
          decoration: BoxDecoration(
            color: const Color(0xFFFFF1E4),
            borderRadius: BorderRadius.circular(28),
          ),
          child: Center(
            child: Image.asset(
              'assets/images/users.webp',
              width: 72,
              height: 72,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          name,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xFF3A1800),
            fontSize: 18,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.4,
            height: 1.0,
          ),
        ),
      ],
    );
  }
}

// ─── Add button ──────────────────────────────────────────────────────────────

class _AddTeamButton extends StatelessWidget {
  final VoidCallback onTap;

  const _AddTeamButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 140,
        height: 140,
        decoration: BoxDecoration(
          color: const Color(0xFF863C15),
          borderRadius: BorderRadius.circular(28),
        ),
        child: const Icon(Icons.add, color: Colors.white, size: 40),
      ),
    );
  }
}
