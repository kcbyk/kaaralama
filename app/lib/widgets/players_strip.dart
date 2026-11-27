import 'package:flutter/material.dart';
import '../models/game_models.dart';
import '../theme/app_theme.dart';
import 'karalama_ui.dart';

/// `.pstrip` gizlenebilir oyuncu şeridi (index.html satır 172-185 birebir)
class PlayersStrip extends StatelessWidget {
  final List<PlayerInfo> players;
  final String selfId;
  final bool collapsed;
  final VoidCallback onToggle;

  const PlayersStrip({
    super.key,
    required this.players,
    required this.selfId,
    required this.collapsed,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    if (collapsed) {
      return Align(
        alignment: Alignment.centerLeft,
        child: KaralamaIconBtn(
          size: 36,
          circular: true,
          tooltip: 'Oyuncuları göster',
          onTap: onToggle,
          icon: const Icon(Icons.group_outlined, size: 18, color: AppTheme.ink),
        ),
      );
    }

    return SizedBox(
      height: 40,
      child: Row(
        children: [
          KaralamaIconBtn(
            size: 40,
            circular: true,
            tooltip: 'Oyuncuları gizle',
            onTap: onToggle,
            icon: const Icon(Icons.group_outlined, size: 20, color: AppTheme.ink),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: players.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final p = players[idx];
                final isMe = p.id == selfId;
                final bg = p.hasGuessed
                    ? AppTheme.okBg
                    : (isMe ? AppTheme.mePillBg : AppTheme.white);

                return Container(
                  padding: const EdgeInsets.fromLTRB(3, 3, 10, 3),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppTheme.ink, width: 2),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KaralamaAvatar(
                        name: p.name,
                        colorValue: p.color,
                        size: 28,
                        fontSize: 13,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${p.score}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.ink,
                        ),
                      ),
                      if (p.hasGuessed) ...[
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: AppTheme.ok,
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
