part of '../settings_screen.dart';

extension _SettingsGraphicsTab on _SettingsScreenState {
  Widget _buildGraphicsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Spacing.xl,
        Spacing.sm,
        Spacing.xl,
        Spacing.xxl,
      ),
      children: [
        const _EdenSectionHeader(title: 'API Gráfica & Otimização'),
        const SizedBox(height: Spacing.md),
        _EdenDropdownRow<bool>(
          label: 'Backend Gráfico:',
          value: _hardwareAccel,
          items: const [
            DropdownMenuItem(
              value: true,
              child: Text('OpenGL 4.5 (Hardware)'),
            ),
            DropdownMenuItem(value: false, child: Text('Software (CPU)')),
          ],
          onChanged: (v) async {
            if (v == null) return;
            _updateState(() => _hardwareAccel = v);
            await _saveSettings();
          },
        ),
        const SizedBox(height: Spacing.sm),
        _EdenDropdownRow<bool>(
          label: 'Sincronização Vertical (VSync):',
          value: _vsyncEnabled,
          items: const [
            DropdownMenuItem(value: true, child: Text('Ativado (60 Hz)')),
            DropdownMenuItem(value: false, child: Text('Desativado')),
          ],
          onChanged: (v) async {
            if (v == null) return;
            _updateState(() => _vsyncEnabled = v);
            await _saveSettings();
          },
        ),
        const SizedBox(height: Spacing.lg),
        const Divider(color: AppColors.borderSubtle),
        const SizedBox(height: Spacing.md),
        const _EdenSectionHeader(title: 'Resolução Interna 3D por Console'),
        const SizedBox(height: Spacing.sm),
        for (final console in _SettingsScreenState._res3dConsoles) ...[
          _EdenDropdownRow<int>(
            label: '${console.label}:',
            value: (_coreResolutions[console.coreId] ?? 2).clamp(1, 3),
            items: const [
              DropdownMenuItem(value: 1, child: Text('1x Nativo')),
              DropdownMenuItem(value: 2, child: Text('2x HD')),
              DropdownMenuItem(value: 3, child: Text('3x Full HD')),
            ],
            onChanged: (v) async {
              if (v == null) return;
              _updateState(() => _coreResolutions[console.coreId] = v);
              NativeBridge.instance.setCoreResolution(console.coreId, v);
              await _saveSettings();
            },
          ),
          const SizedBox(height: Spacing.sm),
        ],
        const SizedBox(height: Spacing.sm),
        const Divider(color: AppColors.borderSubtle),
        const SizedBox(height: Spacing.md),
        const _EdenSectionHeader(title: 'Recursos & Melhorias'),
        const SizedBox(height: Spacing.sm),
        _EdenCheckRow(
          label: 'Aceleração por Hardware & Shader Cache',
          value: _hardwareAccel,
          onChanged: (v) async {
            _updateState(() => _hardwareAccel = v);
            await _saveSettings();
          },
        ),
        _EdenCheckRow(
          label: 'Exibir Moldura (Bezel) ao redor da tela',
          value: _showBezel,
          onChanged: (v) async {
            _updateState(() => _showBezel = v);
            await _saveSettings();
          },
        ),
        _EdenCheckRow(
          label: 'Auto Save / Quick Resume ao sair do jogo',
          value: _autoSaveLoad,
          onChanged: (v) async {
            _updateState(() => _autoSaveLoad = v);
            await _saveSettings();
          },
        ),
        const SizedBox(height: Spacing.md),
        _EdenDropdownRow<String>(
          label: 'Filtro de Escala:',
          value: _globalFilter,
          items: const [
            DropdownMenuItem(value: 'crisp', child: Text('Nítido (Nearest)')),
            DropdownMenuItem(
              value: 'crtScanlines',
              child: Text('CRT Scanlines'),
            ),
            DropdownMenuItem(value: 'lcdGrid', child: Text('LCD Grid')),
          ],
          onChanged: (v) async {
            if (v == null) return;
            _updateState(() => _globalFilter = v);
            await _saveSettings();
          },
        ),
        const SizedBox(height: Spacing.sm),
        _EdenDropdownRow<String>(
          label: 'Proporção da Tela (Aspect Ratio):',
          value: _globalAspect,
          items: const [
            DropdownMenuItem(
              value: 'widescreen',
              child: Text('16:9 (Tela Cheia)'),
            ),
            DropdownMenuItem(value: 'original', child: Text('4:3 (Original)')),
            DropdownMenuItem(
              value: 'pixelPerfect',
              child: Text('Pixel Perfect'),
            ),
          ],
          onChanged: (v) async {
            if (v == null) return;
            _updateState(() => _globalAspect = v);
            await _saveSettings();
          },
        ),
      ],
    );
  }
}
