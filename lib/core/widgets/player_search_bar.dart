import 'package:flutter/material.dart';

import '../theme/bgms_theme.dart';

/// 검색 바 컨트롤 높이. 접근성 최소 터치 영역(48)을 만족시킨다.
const double _controlHeight = 48;

/// 화면 폭에 맞춰 배치하는 플레이어 검색 바.
///
/// 홈과 전적 탭이 같은 위젯을 공유해 검색 UI가 중복되지 않게 한다.
/// 플랫폼 전환·입력·검색 버튼을 한 줄 막대에 넣는다. 큰 글자에서만 플랫폼 전환이 위로 올라간다.
class PlayerSearchBar extends StatelessWidget {
  const PlayerSearchBar({
    super.key,
    required this.controller,
    required this.platform,
    required this.searching,
    required this.onPlatformChanged,
    required this.onSearch,
    required this.onTextChanged,
    this.errorText,
  });

  final TextEditingController controller;
  final String platform;
  final bool searching;
  final String? errorText;
  final ValueChanged<String> onPlatformChanged;
  final VoidCallback onSearch;
  final VoidCallback onTextChanged;

  @override
  Widget build(BuildContext context) {
    final input = ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, child) {
        return TextField(
          controller: controller,
          textInputAction: TextInputAction.search,
          textAlignVertical: TextAlignVertical.center,
          enabled: !searching,
          onChanged: (_) => onTextChanged(),
          onSubmitted: (_) => onSearch(),
          decoration: InputDecoration(
            isDense: true,
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            hintText: '닉네임 검색',
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            suffixIcon: value.text.isEmpty || searching
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    tooltip: '입력 지우기',
                    onPressed: () {
                      controller.clear();
                      onTextChanged();
                    },
                  ),
          ),
        );
      },
    );
    final toggle = _PlatformToggle(
      platform: platform,
      enabled: !searching,
      onChanged: onPlatformChanged,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final stacked = constraints.maxWidth < 314 * scale || scale > 1.28;
        final bar = Container(
          constraints: const BoxConstraints(minHeight: _controlHeight + 4),
          padding: const EdgeInsets.all(2),
          decoration: BgmsShape.box(
            side: BorderSide(
              color: errorText == null ? BgmsColors.border : BgmsColors.danger,
            ),
          ),
          child: Row(
            children: [
              if (!stacked) ...[toggle, const SizedBox(width: 8)],
              Expanded(child: input),
              _SearchButton(searching: searching, onSearch: onSearch),
            ],
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (stacked) ...[
              Align(alignment: Alignment.centerLeft, child: toggle),
              const SizedBox(height: 8),
            ],
            bar,
            if (errorText != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(
                  errorText!,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: BgmsColors.danger),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// 스팀과 카카오를 번갈아 선택하는 소형 토글.
class _PlatformToggle extends StatelessWidget {
  const _PlatformToggle({
    required this.platform,
    required this.enabled,
    required this.onChanged,
  });

  final String platform;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _controlHeight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PlatformChip(
            label: 'Steam',
            value: 'steam',
            selected: platform == 'steam',
            enabled: enabled,
            onChanged: onChanged,
          ),
          _PlatformChip(
            label: 'Kakao',
            value: 'kakao',
            selected: platform == 'kakao',
            enabled: enabled,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _PlatformChip extends StatelessWidget {
  const _PlatformChip({
    required this.label,
    required this.value,
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final String value;
  final bool selected;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: '$label 플랫폼',
      child: InkWell(
        onTap: enabled ? () => onChanged(value) : null,
        customBorder: BgmsShape.ink(size: BgmsShape.cutSmall),
        child: Container(
          height: _controlHeight,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: selected
              ? BgmsShape.box(
                  color: BgmsColors.accent,
                  side: BorderSide.none,
                  size: BgmsShape.cutSmall,
                )
              : null,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: selected ? BgmsColors.bgBase : BgmsColors.textSecondary,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

/// 검색 실행 버튼. 아이콘만 노출하므로 툴팁으로 용도를 설명한다.
class _SearchButton extends StatelessWidget {
  const _SearchButton({required this.searching, required this.onSearch});

  final bool searching;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '전적 검색',
      child: SizedBox(
        width: _controlHeight,
        height: _controlHeight,
        child: FilledButton(
          key: const Key('player_search_submit'),
          onPressed: searching ? null : onSearch,
          style: FilledButton.styleFrom(
            padding: EdgeInsets.zero,
            shape: BgmsShape.ink(size: BgmsShape.cutSmall),
          ),
          child: searching
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.search, size: 22),
        ),
      ),
    );
  }
}
