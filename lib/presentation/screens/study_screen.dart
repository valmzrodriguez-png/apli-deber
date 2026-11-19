import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/study_material.dart';
import '../../services/audio_recorder_service.dart';
import '../controllers/study_controller.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_header.dart';
import 'study_material_screen.dart';

class StudyScreen extends StatefulWidget {
  const StudyScreen({super.key});

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  bool _busy = false;
  final AudioRecorderService _recorder = AudioRecorderService();

  @override
  void dispose() {
    _recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StudyController controller = context.watch<StudyController>();
    final List<StudyMaterial> materials = controller.materials;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Estudio con IA'),
        actions: <Widget>[
          PopupMenuButton<String>(
            tooltip: 'Agregar material',
            onSelected: _busy ? null : (String value) {
                    if (value == 'record') {
                      _recordAudio();
                    } else {
                      _pickMaterial(
                        value == 'audio'
                            ? StudyMaterialType.audio
                            : StudyMaterialType.document,
                      );
                    }
                  },
            itemBuilder: (BuildContext context) {
              return const <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'document',
                  child: ListTile(
                    leading: Icon(Icons.description_rounded),
                    title: Text('Diapositivas o PDF'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'audio',
                  child: ListTile(
                    leading: Icon(Icons.audio_file_rounded),
                    title: Text('Subir audio de clase'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'record',
                  child: ListTile(
                    leading: Icon(Icons.mic_rounded),
                    title: Text('Grabar clase'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ];
            },
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                colors: <Color>[Color(0xFF5B4BDB), Color(0xFF8E7CFF)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: const Color(0xFF5B4BDB).withValues(alpha: 0.24),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Row(
                  children: <Widget>[
                    Icon(
                      Icons.auto_awesome_rounded,
                      color: Colors.white,
                      size: 27,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Convierte tus clases en material de repaso',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Sube diapositivas, PDFs o audios. ApliDeber genera resúmenes, mapas mentales, flashcards y transcripciones para estudiar más rápido.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.86),
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF5B4BDB),
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: _busy ? null : () => _pickMaterial(StudyMaterialType.document),
                        icon: const Icon(Icons.upload_file_rounded, size: 18),
                        label: const Text(
                          'Subir PDF',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white54),
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: _busy ? null : () => _pickMaterial(StudyMaterialType.audio),
                        icon: const Icon(Icons.mic_rounded, size: 18),
                        label: const Text(
                          'Subir audio',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                    ),
                    onPressed: _busy ? null : _recordAudio,
                    icon: const Icon(Icons.mic_rounded, size: 18),
                    label: const Text(
                      'Grabar audio de clase',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_busy) ...<Widget>[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
            const SizedBox(height: 6),
            Text(
              'Analizando el material y creando recursos de estudio…',
              style: TextStyle(
                fontSize: 11.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 24),
          SectionHeader(
            title: 'Mi biblioteca',
            subtitle: materials.isEmpty
                ? 'Aún no has subido material'
                : '${materials.length} ${materials.length == 1 ? 'recurso de estudio' : 'recursos de estudio'}',
          ),
          if (materials.isEmpty)
            EmptyState(
              icon: Icons.school_rounded,
              title: 'Empieza a estudiar con IA',
              message:
                  'Sube tus diapositivas, PDFs o audios de clase para generar resúmenes interactivos, mapas mentales y tarjetas de memoria.',
              actionLabel: 'Subir material',
              onAction: () => _pickMaterial(StudyMaterialType.document),
            )
          else
            ...materials.map(
              (StudyMaterial material) => _MaterialCard(
                material: material,
                onOpen: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          StudyMaterialScreen(materialId: material.id),
                    ),
                  );
                },
                onDelete: () {
                  _delete(material, controller);
                },
              ),
            ),
          if (materials.isEmpty) ...<Widget>[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _pickMaterial(StudyMaterialType.audio),
              icon: const Icon(Icons.audio_file_rounded),
              label: const Text('Subir un audio de clase'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickMaterial(StudyMaterialType type) async {
    final _NewStudyInput? input = await _askDetails(type);
    if (input == null) return;
    final List<String> extensions = type == StudyMaterialType.audio
        ? <String>['mp3', 'm4a', 'wav', 'aac', 'ogg', 'opus']
        : <String>['pdf', 'txt', 'md', 'csv'];
    final PlatformFile? file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (file == null) return;
    final String? path = file.path;
    if (!mounted) return;
    if (path == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo acceder al archivo seleccionado.'),
        ),
      );
      return;
    }

    await _processFile(
      path: path,
      fileName: file.name,
      type: type,
      input: input,
    );
  }

  Future<void> _processFile({
    required String path,
    required String fileName,
    required StudyMaterialType type,
    required _NewStudyInput input,
  }) async {
    if (!mounted) return;
    final StudyController controller = context.read<StudyController>();
    final NavigatorState navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      final StudyMaterial material = await controller.addFromFile(
        path: path,
        fileName: fileName,
        type: type,
        title: input.title,
        transcript: input.transcript,
        outputs: input.outputs,
      );
      if (!mounted) return;
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => StudyMaterialScreen(materialId: material.id),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo procesar el archivo. Intenta de nuevo.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recordAudio() async {
    if (_busy) return;
    final bool permission = await _recorder.hasPermission();
    if (!permission) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Necesitamos permiso de micrófono para grabar la clase.',
          ),
        ),
      );
      return;
    }
    final String? startedPath = await _recorder.start();
    if (startedPath == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo iniciar la grabación.')),
      );
      return;
    }
    if (!mounted) return;
    final String? path = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RecordingDialog(recorder: _recorder),
    );
    if (!mounted) return;
    if (path == null) return;
    final _NewStudyInput? input = await _askDetails(
      StudyMaterialType.audio,
      suggestedTitle: 'Clase grabada ${DateTime.now().day}/${DateTime.now().month}',
    );
    if (input == null || !mounted) return;
    await _processFile(
      path: path,
      fileName: path.split(RegExp(r'[/\\]')).last,
      type: StudyMaterialType.audio,
      input: input,
    );
  }

  Future<_NewStudyInput?> _askDetails(
    StudyMaterialType type, {
    String? suggestedTitle,
  }) async {
    final TextEditingController titleController = TextEditingController(
      text: suggestedTitle ?? '',
    );
    final TextEditingController transcriptController = TextEditingController();
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();
    final bool isAudio = type == StudyMaterialType.audio;
    final List<StudyOutputType> selectedOutputs = List<StudyOutputType>.from(
      StudyOutputType.values,
    );

    final _NewStudyInput? result = await showDialog<_NewStudyInput>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            return AlertDialog(
              title: Text(isAudio ? 'Nuevo audio de clase' : 'Nuevo documento'),
              content: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      TextFormField(
                        controller: titleController,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Título del material',
                          hintText: 'Ej. Clase de álgebra - Unidad 3',
                        ),
                        validator: (String? value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Escribe un título';
                          }
                          return null;
                        },
                      ),
                      if (isAudio) ...<Widget>[
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: transcriptController,
                          maxLines: 4,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            labelText: 'Transcripción (opcional)',
                            hintText:
                                'Pega aquí la transcripción si ya la tienes. Si no, la IA puede generarla al procesar el audio.',
                            alignLabelWithHint: true,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'Salidas que quieres generar',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...StudyOutputType.values.map(
                        (StudyOutputType output) => CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          value: selectedOutputs.contains(output),
                          onChanged: (bool? value) {
                            setDialogState(() {
                              if (value == true) {
                                selectedOutputs.add(output);
                              } else {
                                selectedOutputs.remove(output);
                              }
                            });
                          },
                          title: Text(
                            output.label,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          subtitle: Text(
                            output.description,
                            style: const TextStyle(fontSize: 10.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () {
                    if (selectedOutputs.isEmpty) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(
                          content: Text('Elige al menos una salida.'),
                        ),
                      );
                      return;
                    }
                    if (formKey.currentState?.validate() ?? false) {
                      Navigator.of(dialogContext).pop(
                        _NewStudyInput(
                          title: titleController.text.trim(),
                          transcript: transcriptController.text.trim(),
                          outputs: List<StudyOutputType>.from(selectedOutputs),
                        ),
                      );
                    }
                  },
                  child: const Text('Elegir archivo'),
                ),
              ],
            );
          },
        );
      },
    );
    titleController.dispose();
    transcriptController.dispose();
    return result;
  }

  Future<void> _delete(
    StudyMaterial material,
    StudyController controller,
  ) async {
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
    if (confirmed) {
      await controller.delete(material.id);
    }
  }
}

class _MaterialCard extends StatelessWidget {
  const _MaterialCard({
    required this.material,
    required this.onOpen,
    required this.onDelete,
  });

  final StudyMaterial material;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isAudio = material.type == StudyMaterialType.audio;
    final Color accent = isAudio
        ? const Color(0xFFE17055)
        : theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onOpen,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        material.summary.replaceAll('\n', ' '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.35,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              material.type.label,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: accent,
                              ),
                            ),
                          ),
                          Text(
                            '${material.flashcards.length} tarjetas · ${material.keyPoints.length} ideas',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: Icon(
                    Icons.more_vert_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  onSelected: (String value) {
                    if (value == 'delete') onDelete();
                  },
                  itemBuilder: (BuildContext context) {
                    return const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Text('Eliminar'),
                      ),
                    ];
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecordingDialog extends StatefulWidget {
  const _RecordingDialog({required this.recorder});

  final AudioRecorderService recorder;

  @override
  State<_RecordingDialog> createState() => _RecordingDialogState();
}

class _RecordingDialogState extends State<_RecordingDialog> {
  int _seconds = 0;
  Timer? _timer;
  bool _stopping = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _seconds++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _stop() async {
    if (_stopping) return;
    setState(() => _stopping = true);
    final String? path = await widget.recorder.stop();
    if (!mounted) return;
    Navigator.of(context).pop(path);
  }

  Future<void> _cancel() async {
    if (_stopping) return;
    setState(() => _stopping = true);
    await widget.recorder.cancel();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final String minutes = (_seconds ~/ 60).toString().padLeft(2, '0');
    final String seconds = (_seconds % 60).toString().padLeft(2, '0');
    return AlertDialog(
      title: const Text('Grabando clase'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.mic_rounded, size: 54, color: Color(0xFFE17055)),
          const SizedBox(height: 10),
          Text(
            '$minutes:$seconds',
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Puedes dejar el teléfono cerca del profesor. Al detener, la app transcribirá y generará el material.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _stopping ? null : _cancel,
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _stopping ? null : _stop,
          icon: const Icon(Icons.stop_rounded),
          label: const Text('Detener y procesar'),
        ),
      ],
    );
  }
}

class _NewStudyInput {
  const _NewStudyInput({
    required this.title,
    required this.transcript,
    required this.outputs,
  });

  final String title;
  final String transcript;
  final List<StudyOutputType> outputs;
}

