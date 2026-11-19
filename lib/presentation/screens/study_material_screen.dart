import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/utils/app_date_utils.dart';
import '../../data/models/study_material.dart';
import '../controllers/study_controller.dart';

class StudyMaterialScreen extends StatefulWidget {
  const StudyMaterialScreen({super.key, required this.materialId});

  final String materialId;

  @override
  State<StudyMaterialScreen> createState() => _StudyMaterialScreenState();
}

class _StudyMaterialScreenState extends State<StudyMaterialScreen> {
  Future<void> _delete(StudyMaterial material) async {
    final bool confirmed = await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) {
            return AlertDialog(
              title: const Text('Eliminar material'),
              content: Text('¿Deseas eliminar «${material.title}»?'),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('Eliminar'),
                ),
              ],
            );
          },
        ) ??
        false;
    if (!confirmed || !mounted) return;
    await context.read<StudyController>().delete(material.id);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _editTranscript(StudyMaterial material) async {
    final TextEditingController controller = TextEditingController(
      text: material.transcript,
    );
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Editar transcripción'),
          content: SizedBox(
            width: 520,
            child: TextField(
              controller: controller,
              maxLines: 10,
              minLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Pega o escribe la transcripción de tu clase…',
                alignLabelWithHint: true,
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('Guardar'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (result == null || !mounted) return;
    await context.read<StudyController>().updateTranscript(
      material.id,
      result,
    );
  }

  Future<void> _copyMindMap(MindMapNode node) async {
    await Clipboard.setData(ClipboardData(text: node.toMermaid()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Mapa mental copiado en formato Mermaid.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StudyController controller = context.watch<StudyController>();
    final StudyMaterial? material = controller.byId(widget.materialId);

    if (material == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Material de estudio')),
        body: const Center(
          child: Text('Este material ya no está disponible.'),
        ),
      );
    }

    final bool isAudio = material.type == StudyMaterialType.audio;
    final bool hasTranscript = material.hasOutput(StudyOutputType.transcript);
    final bool showTranscript =
        hasTranscript && isAudio && material.showTranscript;
    final bool showSummary = material.hasOutput(StudyOutputType.summary);
    final bool showMindMap = material.hasOutput(StudyOutputType.mindMap);
    final bool showFlashcards = material.hasOutput(StudyOutputType.flashcards);
    final Color accent = isAudio
        ? const Color(0xFFE17055)
        : theme.colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Material de estudio'),
        actions: <Widget>[
          PopupMenuButton<String>(
            onSelected: (String value) {
              if (value == 'transcript') _editTranscript(material);
              if (value == 'delete') _delete(material);
            },
            itemBuilder: (BuildContext context) {
              return <PopupMenuEntry<String>>[
                const PopupMenuItem<String>(
                  value: 'transcript',
                  child: Text('Editar transcripción'),
                ),
                const PopupMenuItem<String>(
                  value: 'delete',
                  child: Text('Eliminar material'),
                ),
              ];
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        isAudio
                            ? Icons.audio_file_rounded
                            : Icons.description_rounded,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            material.title,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${material.type.label} · ${AppDateUtils.formatShortDate(material.createdAt)}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (material.fileName.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.attach_file_rounded,
                        size: 14,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          material.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (isAudio && hasTranscript) ...<Widget>[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const <ButtonSegment<bool>>[
                        ButtonSegment<bool>(
                          value: false,
                          label: Text('Resumen visual'),
                          icon: Icon(Icons.auto_awesome_rounded, size: 16),
                        ),
                        ButtonSegment<bool>(
                          value: true,
                          label: Text('Transcripción'),
                          icon: Icon(Icons.subject_rounded, size: 16),
                        ),
                      ],
                      selected: <bool>{material.showTranscript},
                      onSelectionChanged: (Set<bool> selection) {
                        controller.toggleTranscript(
                          material.id,
                          show: selection.first,
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (showTranscript) ...<Widget>[
            _TranscriptCard(
              transcript: material.transcript,
              onEdit: () => _editTranscript(material),
            ),
          ] else ...<Widget>[
            if (showSummary) ...<Widget>[
              _SectionCard(
                icon: Icons.summarize_rounded,
                title: 'Resumen',
                accent: accent,
                child: Text(
                  material.summary.isEmpty
                      ? 'No se generó un resumen para este material.'
                      : material.summary,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (showSummary && material.keyPoints.isNotEmpty) ...<Widget>[
              _SectionCard(
                icon: Icons.lightbulb_rounded,
                title: 'Puntos clave',
                accent: accent,
                child: Column(
                  children: material.keyPoints
                      .map(
                        (String point) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Container(
                                margin: const EdgeInsets.only(top: 5),
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  point,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.4,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (showMindMap) ...<Widget>[
              _SectionCard(
                icon: Icons.account_tree_rounded,
                title: 'Mapa mental',
                accent: accent,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => _copyMindMap(material.mindMap),
                        icon: const Icon(Icons.copy_all_rounded, size: 18),
                        label: const Text('Copiar Mermaid'),
                      ),
                    ),
                    _MindMapView(
                      node: material.mindMap,
                      accent: accent,
                      depth: 0,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (showFlashcards) ...<Widget>[
              _SectionCard(
                icon: Icons.style_rounded,
                title: 'Flashcards',
                subtitle: 'Toca una tarjeta para ver la respuesta',
                accent: accent,
                child: Column(
                  children: material.flashcards
                      .map((Flashcard card) => _FlashcardTile(card: card))
                      .toList(),
                ),
              ),
            ],
            if (isAudio && hasTranscript) ...<Widget>[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () => _editTranscript(material),
                icon: const Icon(Icons.edit_note_rounded),
                label: const Text('Agregar o editar transcripción'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.child,
    required this.accent,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget child;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 18, color: accent),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
          if (subtitle != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: TextStyle(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _TranscriptCard extends StatelessWidget {
  const _TranscriptCard({required this.transcript, required this.onEdit});

  final String transcript;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.subject_rounded,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Transcripción',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: const Text('Editar'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SelectableText(
            transcript.trim().isEmpty
                ? 'Todavía no hay transcripción. Usa «Editar» para pegarla o escribirla.'
                : transcript,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.55,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _FlashcardTile extends StatefulWidget {
  const _FlashcardTile({required this.card});

  final Flashcard card;

  @override
  State<_FlashcardTile> createState() => _FlashcardTileState();
}

class _FlashcardTileState extends State<_FlashcardTile> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _revealed = !_revealed),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      _revealed
                          ? Icons.check_circle_rounded
                          : Icons.help_outline_rounded,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        widget.card.question,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_revealed) ...<Widget>[
                  const SizedBox(height: 7),
                  Text(
                    widget.card.answer,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ] else ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    'Toca para revelar',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MindMapView extends StatelessWidget {
  const _MindMapView({
    required this.node,
    required this.accent,
    required this.depth,
  });

  final MindMapNode node;
  final Color accent;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isRoot = depth == 0;
    return Padding(
      padding: EdgeInsets.only(left: depth == 0 ? 0 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isRoot
                  ? accent.withValues(alpha: 0.14)
                  : theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: isRoot
                    ? accent.withValues(alpha: 0.3)
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Text(
              node.title,
              style: TextStyle(
                fontSize: isRoot ? 12.5 : 11.5,
                fontWeight: isRoot ? FontWeight.w800 : FontWeight.w600,
                color: isRoot ? accent : theme.colorScheme.onSurface,
              ),
            ),
          ),
          if (node.children.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(left: 12, top: 2, bottom: 2),
              padding: const EdgeInsets.only(left: 10, top: 4),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: accent.withValues(alpha: 0.25),
                    width: 1.5,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: node.children
                    .map(
                      (MindMapNode child) => Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: _MindMapView(
                          node: child,
                          accent: accent,
                          depth: depth + 1,
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}
