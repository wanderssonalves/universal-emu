part of 'player_screen.dart';

extension _PlayerScreenModals on _PlayerScreenState {
  void _openAchievementsModal() {
    showDialog<void>(
      context: context,
      builder: (_) => PlayerAchievementsDialog(
        summary: _session.raGameSummary(),
        raConnected: PlayerProfileStore.instance.raConnected,
      ),
    );
  }

  void _openCoreOptionsModal() {
    CoreOptionsSheet.show(
      context,
      coreName: widget.coreId,
    );
  }

  void _openCheatsModal() {
    CheatsSheet.show(
      context,
      gameSlug: _gameId,
      gameTitle: widget.gameTitle,
    );
  }

  void _openPerGameSettingsModal() {
    PerGameSettingsSheet.show(
      context,
      gameId: _gameId,
      gameTitle: widget.gameTitle,
      onChanged: _applyPerGameOverride,
    );
  }
}
