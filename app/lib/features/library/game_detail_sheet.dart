import 'package:flutter/material.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/profile/player_profile.dart';

class SaveStateSlot {
  final int index;
  final bool occupied;
  final String? updatedAt;

  const SaveStateSlot({
    required this.index,
    required this.occupied,
    this.updatedAt,
  });
}

class GameDetailSheet extends StatefulWidget {
  final String title;
  final String system;
  final String rawSystem;
  final String coreName;
  final String? romPath;
  final List<String> discs;
  final List<SaveStateSlot> saveSlots;
  final void Function(int selectedDiscIndex, int? selectedSaveSlot) onPlay;

  const GameDetailSheet({
    super.key,
    required this.title,
    required this.system,
    this.rawSystem = '',
    required this.coreName,
    this.romPath,
    required this.onPlay,
    this.discs = const <String>['Disco 1'],
    this.saveSlots = const <SaveStateSlot>[
      SaveStateSlot(index: 1, occupied: true, updatedAt: 'Hoje, 14:20'),
      SaveStateSlot(index: 2, occupied: false),
      SaveStateSlot(index: 3, occupied: false),
      SaveStateSlot(index: 4, occupied: false),
    ],
  });

  @override
  State<GameDetailSheet> createState() => _GameDetailSheetState();
}

class _GameDetailSheetState extends State<GameDetailSheet> {
  int _selectedDiscIndex = 0;
  int? _selectedSaveSlot;
  bool _loadingRa = false;
  Map<String, dynamic>? _raSummary;
  String? _raError;

  @override
  void initState() {
    super.initState();
    if (PlayerProfileStore.instance.raConnected &&
        widget.romPath != null &&
        widget.rawSystem.isNotEmpty) {
      _loadAchievements();
    }
  }

  Future<void> _loadAchievements() async {
    if (widget.romPath == null || widget.rawSystem.isEmpty) return;
    setState(() {
      _loadingRa = true;
      _raError = null;
    });
    final res = await NativeBridge.instance.raPreviewGame(
      widget.rawSystem,
      widget.romPath!,
    );
    if (!mounted) return;
    setState(() {
      _loadingRa = false;
      _raSummary = res.summary;
      _raError = res.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasMultipleDiscs = widget.discs.length > 1;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 72,
                    decoration: BoxDecoration(
                      color: Colors.white10,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.videogame_asset,
                      size: 28,
                      color: Colors.white54,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${widget.system} • Core ${widget.coreName}',
                          style: const TextStyle(color: Colors.white60),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (hasMultipleDiscs) ...[
                const SizedBox(height: 20),
                Text(
                  'Selecionar disco',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (int i = 0; i < widget.discs.length; i++)
                      ChoiceChip(
                        label: Text(widget.discs[i]),
                        selected: _selectedDiscIndex == i,
                        onSelected: (_) =>
                            setState(() => _selectedDiscIndex = i),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              Text(
                'Slots de Save State',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Início normal'),
                    selected: _selectedSaveSlot == null,
                    onSelected: (_) =>
                        setState(() => _selectedSaveSlot = null),
                  ),
                  for (final slot in widget.saveSlots)
                    ChoiceChip(
                      label: Text(
                        slot.occupied
                            ? 'Slot ${slot.index} (${slot.updatedAt ?? 'Salvo'})'
                            : 'Slot ${slot.index} (Vazio)',
                      ),
                      selected: _selectedSaveSlot == slot.index,
                      onSelected: slot.occupied
                          ? (_) =>
                              setState(() => _selectedSaveSlot = slot.index)
                          : null,
                    ),
                ],
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onPlay(_selectedDiscIndex, _selectedSaveSlot);
                },
                icon: const Icon(Icons.play_arrow),
                label: Text(
                  _selectedSaveSlot != null
                      ? 'Jogar (Carregar Slot $_selectedSaveSlot)'
                      : 'Jogar',
                ),
              ),
              if (widget.romPath != null) ...[
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Icon(Icons.emoji_events, size: 18, color: Color(0xFFF59E0B)),
                    const SizedBox(width: 8),
                    const Text(
                      'Conquistas RetroAchievements',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    const Spacer(),
                    if (_raSummary != null)
                      Text(
                        '${_raSummary!['unlockedAchievements']}/${_raSummary!['totalAchievements']} • ${_raSummary!['pointsUnlocked']}/${_raSummary!['pointsAvailable']} pts',
                        style: const TextStyle(fontSize: 12, color: Colors.white70),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (!PlayerProfileStore.instance.raConnected)
                  const Text(
                    'Conecte sua conta RetroAchievements em Ajustes para ver e desbloquear conquistas.',
                    style: TextStyle(fontSize: 12, color: Colors.white54),
                  )
                else if (_loadingRa)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else if (_raError != null)
                  Text(
                    _raError!,
                    style: const TextStyle(fontSize: 12, color: Colors.white54),
                  )
                else if (_raSummary != null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 210),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: ((_raSummary!['achievements'] as List<dynamic>?) ?? const []).length,
                      separatorBuilder: (_, __) => const Divider(height: 8, color: Colors.white10),
                      itemBuilder: (_, i) {
                        final a = ((_raSummary!['achievements'] as List<dynamic>)[i])
                            as Map<String, dynamic>;
                        final unlocked = (a['unlocked'] as bool?) ?? false;
                        return Row(
                          children: [
                            Icon(
                              unlocked ? Icons.emoji_events : Icons.lock_outline,
                              size: 18,
                              color: unlocked ? const Color(0xFFF59E0B) : Colors.white38,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (a['title'] as String?) ?? '',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: unlocked ? Colors.white : Colors.white60,
                                    ),
                                  ),
                                  Text(
                                    (a['description'] as String?) ?? '',
                                    style: const TextStyle(fontSize: 11, color: Colors.white54),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${a['points']} pts',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: unlocked ? const Color(0xFF10B981) : Colors.white38,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
