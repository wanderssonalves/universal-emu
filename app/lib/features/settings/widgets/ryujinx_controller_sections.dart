part of 'ryujinx_controller_config.dart';

extension _RyujinxControllerSections on _RyujinxControllerConfigState {
  Widget _buildLeftColumn() {
    return Column(
      children: [
        _sectionCard(
          child: Column(
            children: [
              _bindRow('ZL', _map['ZL'] ?? 'Left Trigger'),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _bindRow('L', _map['L'] ?? 'L')),
                  const SizedBox(width: 6),
                  Expanded(child: _bindRow('-', _map['-'] ?? 'Select')),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _buildStickCard(
          title: 'Analógico Esquerdo',
          buttonKey: 'L Stick Button',
          defaultButton: 'L3',
          stickKey: 'Left Stick',
          defaultStick: 'Left Stick',
          stick: _leftStick,
          onChanged: (next) => _updateState(() => _leftStick = next),
        ),
        const SizedBox(height: 10),
        _sectionCard(
          title: 'Direcional (D-Pad)',
          child: Column(
            children: [
              _bindRow('Cima', _map['Up'] ?? 'Up', keyName: 'Up'),
              const SizedBox(height: 6),
              _bindRow('Baixo', _map['Down'] ?? 'Down', keyName: 'Down'),
              const SizedBox(height: 6),
              _bindRow('Esquerda', _map['Left'] ?? 'Left', keyName: 'Left'),
              const SizedBox(height: 6),
              _bindRow('Direita', _map['Right'] ?? 'Right', keyName: 'Right'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCenterColumn() {
    return Column(
      children: [
        _sectionCard(
          child: Column(
            children: [
              SizedBox(
                height: 250,
                width: double.infinity,
                child: CustomPaint(
                  painter: _ProControllerPainter(
                    highlightedButton: _listeningKey,
                    liveMask: _liveMask,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Two analog stick deadzone/range visualizers (live movement!)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _stickVisualizer(_leftStick.deadzone, 'L', _liveLx, _liveLy),
                  const SizedBox(width: 28),
                  _stickVisualizer(_rightStick.deadzone, 'R', _liveRx, _liveRy),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _sectionCard(
          title: 'Limite de Gatilho (Trigger Threshold)',
          child: _sliderRow(
            '',
            _triggerThreshold,
            0.05,
            0.95,
            (v) => _updateState(() => _triggerThreshold = v),
          ),
        ),
        const SizedBox(height: 10),
        _sectionCard(
          child: Row(
            children: [
              Expanded(
                child: _featureToggle(
                  'Motion',
                  _motion,
                  (v) => _updateState(() => _motion = v),
                ),
              ),
              Container(width: 1, height: 48, color: AppColors.borderSubtle),
              Expanded(
                child: _featureToggle(
                  'Rumble',
                  _rumble,
                  (v) => _updateState(() => _rumble = v),
                ),
              ),
              Container(width: 1, height: 48, color: AppColors.borderSubtle),
              Expanded(
                child: _featureToggle(
                  'LED',
                  _led,
                  (v) => _updateState(() => _led = v),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRightColumn() {
    return Column(
      children: [
        _sectionCard(
          child: Column(
            children: [
              _bindRow('ZR', _map['ZR'] ?? 'Right Trigger'),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _bindRow('+', _map['+'] ?? 'Start')),
                  const SizedBox(width: 6),
                  Expanded(child: _bindRow('R', _map['R'] ?? 'R')),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _sectionCard(
          title: 'Botões',
          child: Column(
            children: [
              _bindRow('A', _map['A'] ?? 'A'),
              const SizedBox(height: 6),
              _bindRow('B', _map['B'] ?? 'B'),
              const SizedBox(height: 6),
              _bindRow('X', _map['X'] ?? 'X'),
              const SizedBox(height: 6),
              _bindRow('Y', _map['Y'] ?? 'Y'),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _buildStickCard(
          title: 'Analógico Direito',
          buttonKey: 'R Stick Button',
          defaultButton: 'R3',
          stickKey: 'Right Stick',
          defaultStick: 'Right Stick',
          stick: _rightStick,
          onChanged: (next) => _updateState(() => _rightStick = next),
        ),
      ],
    );
  }

  Widget _buildStickCard({
    required String title,
    required String buttonKey,
    required String defaultButton,
    required String stickKey,
    required String defaultStick,
    required RyujinxStickConfig stick,
    required ValueChanged<RyujinxStickConfig> onChanged,
  }) {
    return _sectionCard(
      title: title,
      child: Column(
        children: [
          _bindRow('Botão', _map[buttonKey] ?? defaultButton, keyName: buttonKey),
          const SizedBox(height: 6),
          _bindRow('Stick', _map[stickKey] ?? defaultStick, keyName: stickKey),
          const Divider(height: 18),
          _checkRow('Inverter Eixo X', stick.invertX, (v) => onChanged(stick.copyWith(invertX: v))),
          _checkRow('Inverter Eixo Y', stick.invertY, (v) => onChanged(stick.copyWith(invertY: v))),
          _checkRow('Girar 90° Horário', stick.rotate90, (v) => onChanged(stick.copyWith(rotate90: v))),
          const Divider(height: 16),
          _sliderRow('Zona Morta', stick.deadzone, 0.0, 0.5, (v) => onChanged(stick.copyWith(deadzone: v))),
          _sliderRow('Alcance', stick.range, 0.5, 1.5, (v) => onChanged(stick.copyWith(range: v))),
        ],
      ),
    );
  }

  Widget _sectionCard({String? title, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Spacing.md),
      decoration: AppTheme.cardDecoration(radius: Radii.md),
      child: Column(
        children: [
          if (title != null) ...[
            Text(
              title,
              style: AppTypography.caption.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: Spacing.sm),
          ],
          child,
        ],
      ),
    );
  }

  Widget _bindRow(String label, String value, {String? keyName}) {
    final k = keyName ?? label;
    final active = _listeningKey == k;
    return Row(
      children: [
        SizedBox(
          width: 58,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.caption.copyWith(color: AppColors.textMuted),
          ),
        ),
        Expanded(
          child: GestureDetector(
            onTap: () => _captureBinding(k),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.sm,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: active ? AppColors.accentSoft : AppColors.surfaceAlt,
                  borderRadius: Radii.xsAll,
                  border: Border.all(
                    color: active ? AppColors.accent : AppColors.border,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  active ? '...' : value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.mono.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: active ? AppColors.accent : AppColors.text,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _checkRow(String label, bool val, ValueChanged<bool> onChanged) {
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Checkbox(
              value: val,
              activeColor: AppColors.accent,
              checkColor: AppColors.onAccent,
              onChanged: (v) => onChanged(v ?? false),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(color: AppColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sliderRow(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Column(
      children: [
        if (label.isNotEmpty)
          Text(
            label,
            style: AppTypography.caption.copyWith(color: AppColors.textMuted),
          ),
        Row(
          children: [
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 6),
                ),
                child: Slider(
                  value: value.clamp(min, max),
                  min: min,
                  max: max,
                  activeColor: AppColors.accent,
                  inactiveColor: AppColors.border,
                  onChanged: onChanged,
                ),
              ),
            ),
            SizedBox(
              width: 36,
              child: Text(
                value.toStringAsFixed(2).replaceAll('.', ','),
                style: AppTypography.mono.copyWith(
                  fontSize: 11,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _stickVisualizer(double deadzone, String label, double x, double y) {
    final dx = (x * 32).clamp(-32.0, 32.0);
    final dy = (y * 32).clamp(-32.0, 32.0);
    return Container(
      width: 78,
      height: 78,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.surfaceAlt,
        border: Border.all(color: AppColors.border, width: 1.4),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 78 * deadzone.clamp(0.08, 0.9),
            height: 78 * deadzone.clamp(0.08, 0.9),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.45),
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(dx, dy),
            child: Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: AppColors.accent,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _featureToggle(String label, bool val, ValueChanged<bool> onChanged) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: val,
                activeColor: AppColors.accent,
                checkColor: AppColors.onAccent,
                onChanged: (v) => onChanged(v ?? false),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.caption.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: Radii.xsAll,
            border: Border.all(color: AppColors.border),
          ),
          child: const Icon(
            Icons.settings,
            size: 14,
            color: AppColors.textMuted,
          ),
        ),
      ],
    );
  }

  Widget _dropdown({
    required String value,
    required List<String> items,
    required ValueChanged<String> onChanged,
  }) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.xsAll,
        border: Border.all(color: AppColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          dropdownColor: AppColors.surfaceAlt,
          style: AppTypography.caption.copyWith(
            fontSize: 12.5,
            color: AppColors.text,
          ),
          items: items
              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }

  Widget _squareIconBtn(IconData icon, String tooltip, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: Radii.xsAll,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: Radii.xsAll,
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon, size: 17, color: AppColors.textMuted),
        ),
      ),
    );
  }
}
