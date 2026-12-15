import 'dart:math';
import 'dart:io';
import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StraAiScreen extends StatefulWidget {
  const StraAiScreen({super.key});
  @override
  State<StraAiScreen> createState() => _StraAiScreenState();
}

class _StraAiScreenState extends State<StraAiScreen> {
  bool uploading = false;
  bool recording = false;
  final AudioRecorder recorder = AudioRecorder();
  String? message;
  List<Map<String, dynamic>> jobs = [];
  SupabaseClient get db => Supabase.instance.client;

  @override
  void initState() { super.initState(); _refresh(); }

  @override
  void dispose() { unawaited(recorder.dispose()); super.dispose(); }

  Future<void> _refresh() async {
    final user = db.auth.currentUser;
    if (user == null) return;
    try {
      final rows = await db.from('song_analyses').select(
        'id, original_filename, status, analysis_result, error_message, created_at'
      ).eq('user_id', user.id).order('created_at', ascending: false).limit(30);
      if (mounted) setState(() => jobs = List<Map<String,dynamic>>.from(rows));
    } catch (e) { if (mounted) setState(() => message = 'No se pudo cargar el historial: ' + e.toString()); }
  }

  Future<void> _upload() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp3','wav','m4a','aac','flac','ogg'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) throw Exception('No se pudo leer el archivo.');
      await _saveAudio(file.name, bytes, (file.extension ?? 'mp3').toLowerCase());
    } catch (e) {
      if (mounted) setState(() { uploading = false; message = 'No se pudo importar el audio: ' + e.toString(); });
    }
  }

  Future<void> _toggleRecording() async {
    if (uploading) return;
    try {
      if (!recording) {
        final allowed = await recorder.hasPermission();
        if (!allowed) throw Exception('STRA necesita permiso de micrófono para grabar.');
        final directory = await getTemporaryDirectory();
        final path = directory.path + '/stra-recording-' +
          DateTime.now().microsecondsSinceEpoch.toString() + '.m4a';
        await recorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc, sampleRate: 44100, numChannels: 2),
          path: path,
        );
        if (mounted) setState(() { recording = true; message = 'Grabando… pulsa «Detener» para guardar la toma.'; });
      } else {
        final path = await recorder.stop();
        if (mounted) setState(() => recording = false);
        if (path == null) throw Exception('No se pudo finalizar la grabación.');
        final bytes = await File(path).readAsBytes();
        await _saveAudio('grabacion-' + DateTime.now().toIso8601String() + '.m4a', bytes, 'm4a');
      }
    } catch (e) {
      if (mounted) setState(() { recording = false; uploading = false; message = 'Error de grabación: ' + e.toString(); });
    }
  }

  Future<void> _saveAudio(String fileName, List<int> bytes, String ext) async {
    final user = db.auth.currentUser;
    if (user == null) throw Exception('Inicia sesión para guardar análisis.');
    if (bytes.isEmpty) throw Exception('El archivo de audio está vacío.');
    if (bytes.length > 40 * 1024 * 1024) throw Exception('El límite es 40 MB por archivo.');
    setState(() { uploading = true; message = null; });
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final nonce = DateTime.now().microsecondsSinceEpoch.toString() + '_' +
      Random.secure().nextInt(1 << 32).toString();
    final path = user.id + '/' + nonce + '-' + safeName;
    final mime = switch (ext) {
      'wav' => 'audio/wav', 'm4a' => 'audio/mp4', 'aac' => 'audio/aac',
      'flac' => 'audio/flac', 'ogg' => 'audio/ogg', _ => 'audio/mpeg',
    };
    await db.storage.from('audio-uploads').uploadBinary(
      path, bytes, fileOptions: FileOptions(contentType: mime, upsert: false));
    final row = await db.from('song_analyses').insert({
      'user_id': user.id, 'original_filename': fileName, 'storage_path': path,
      'mime_type': mime, 'file_size': bytes.length, 'status': 'queued',
    }).select('id').single();
    if (!mounted) return;
    setState(() { uploading = false; message = 'Audio guardado. Trabajo añadido a la cola STRA AI.'; });
    await _refresh();
    try { await db.functions.invoke('analyze-song', body: {'analysis_id': row['id']}); await _refresh(); }
    catch (_) { /* La tarea permanece en cola hasta configurar el motor de inferencia. */ }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF080808),
    body: SafeArea(child: RefreshIndicator(
      onRefresh: _refresh, color: Colors.white,
      child: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('STRA AI', style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
        const SizedBox(height: 8),
        const Text('Tu laboratorio de análisis musical.', style: TextStyle(color: Colors.white60)),
        const SizedBox(height: 24),
        Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(
          color: const Color(0xFF171717), borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFF303030))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.graphic_eq, color: Colors.white, size: 34),
            const SizedBox(height: 14),
            const Text('Analiza una canción', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('Importa audio MP3, WAV, M4A, AAC, FLAC u OGG. El archivo se guarda en tu espacio privado.', style: TextStyle(color: Colors.white60, height: 1.5)),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(child: FilledButton.icon(
                onPressed: uploading || recording ? null : _upload,
                icon: uploading ? const SizedBox(width: 18,height: 18,child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.upload_file),
                label: const Text('Importar audio'),
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 15)))),
              const SizedBox(width: 10),
              Expanded(child: OutlinedButton.icon(
                onPressed: uploading ? null : _toggleRecording,
                icon: Icon(recording ? Icons.stop_circle : Icons.mic),
                label: Text(recording ? 'Detener' : 'Grabar'),
                style: OutlinedButton.styleFrom(foregroundColor: recording ? Colors.redAccent : Colors.white, padding: const EdgeInsets.symmetric(vertical: 15)))),
            ]),
            const SizedBox(height: 8),
            const Text('MP3, WAV, M4A, AAC, FLAC u OGG · máximo 40 MB por archivo.', style: TextStyle(color: Colors.white38, fontSize: 11)),
        ])),
        const SizedBox(height: 26),
        const Text('CAPACIDADES DEL MOTOR', style: TextStyle(color: Colors.white54, fontSize: 11, letterSpacing: 1.3, fontWeight: FontWeight.bold)),
        const SizedBox(height: 14),
        _feature(Icons.music_note,'Acordes y armonía','Tonalidad, progresiones e inversiones.'),
        _feature(Icons.speed,'Tempo y estructura','BPM, compás y secciones.'),
        _feature(Icons.piano,'Separación instrumental','Voz, guitarra, bajo, piano y batería.'),
        _feature(Icons.tab,'Tablaturas','Riffs, solos y líneas de bajo.'),
        _feature(Icons.library_music,'Partituras','Notación, MusicXML y MIDI.'),
        const SizedBox(height: 24),
        Row(children: [const Expanded(child: Text('Mis análisis',style: TextStyle(color: Colors.white,fontSize:19,fontWeight: FontWeight.bold))),IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh,color:Colors.white70))]),
        if (message != null) Padding(padding: const EdgeInsets.only(bottom:12), child: Text(message!,style:const TextStyle(color:Colors.white70))),
        if (jobs.isEmpty) const Text('Tus análisis aparecerán aquí.',style:TextStyle(color:Colors.white38))
        else ...jobs.map((j) => _analysisCard(j)),
        /*
          final result = j['analysis_result'];
          final status = j['status']?.toString() ?? 'queued';
          final label = status == 'completed' ? 'Completado' : status == 'processing' ? 'Analizando' : status == 'failed' ? 'Error' : 'En cola';
          final key = result is Map && result['key'] != null ? ' · ' + result['key'].toString() : '';
          return Card(color:const Color(0xFF171717),child:ListTile(
            leading:const Icon(Icons.audio_file,color:Colors.white70),
            title:Text(j['original_filename']?.toString() ?? 'Audio',maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white)),
            subtitle:Text(label + key,style:const TextStyle(color:Colors.white54)),
          ));
        }), */
        const SizedBox(height:16),
        const Text('La transcripción real necesita un motor de inferencia conectado en servidor. STRA no inventará acordes ni partituras: solo publicará resultados procesados.',style:TextStyle(color:Colors.white38,fontSize:11,height:1.5)),
      ]),
    )),
  );

  Widget _feature(IconData icon,String title,String desc) => Padding(
    padding:const EdgeInsets.only(bottom:12),
    child:Row(children:[
      Container(width:40,height:40,decoration:BoxDecoration(color:const Color(0xFF1D1D1D),borderRadius:BorderRadius.circular(12)),child:Icon(icon,color:Colors.white70)),
      const SizedBox(width:12),
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(title,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w600)),
        const SizedBox(height:3),Text(desc,style:const TextStyle(color:Colors.white54,fontSize:12)),
      ])),
    ]),
  );

  String _formatResult(dynamic value) {
    if (value == null) return '';
    if (value is List) return value.map((e) => e.toString()).join('  ·  ');
    if (value is Map) return value.entries.map((e) => e.key.toString() + ': ' + e.value.toString()).join('\n');
    return value.toString();
  }

  Widget _resultLine(String label, dynamic value) {
    final text = _formatResult(value);
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label.toUpperCase(), style: const TextStyle(color: Colors.white38, fontSize: 10, letterSpacing: 1.1)),
        const SizedBox(height: 4),
        SelectableText(text, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.5, fontFamily: 'monospace')),
      ]),
    );
  }

  Widget _analysisCard(Map<String, dynamic> j) {
    final result = j['analysis_result'];
    final status = j['status']?.toString() ?? 'queued';
    final label = status == 'completed' ? 'Completado' : status == 'processing' ? 'Analizando' : status == 'failed' ? 'Error' : 'En cola';
    final key = result is Map && result['key'] != null ? ' · ' + result['key'].toString() : '';
    return Card(
      color: const Color(0xFF171717),
      child: ExpansionTile(
        leading: Icon(
          status == 'completed' ? Icons.check_circle_outline : status == 'failed' ? Icons.error_outline : Icons.hourglass_top,
          color: status == 'completed' ? Colors.greenAccent : Colors.white54,
        ),
        title: Text(j['original_filename']?.toString() ?? 'Audio', maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white)),
        subtitle: Text(label + key, style: const TextStyle(color: Colors.white54)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          if (status == 'failed' && j['error_message'] != null)
            _resultLine('Error', j['error_message']),
          if (result is Map) ...[
            _resultLine('Tonalidad', result['key']),
            _resultLine('Tempo · BPM', result['bpm']),
            _resultLine('Compás', result['time_signature']),
            _resultLine('Acordes', result['chords']),
            _resultLine('Estructura', result['structure']),
            _resultLine('Tablatura de guitarra', result['guitar_tab']),
            _resultLine('Tablatura de bajo', result['bass_tab']),
            _resultLine('Partitura piano', result['piano_notation']),
            _resultLine('MusicXML', result['musicxml']),
            _resultLine('MIDI', result['midi']),
            _resultLine('Pistas separadas', result['instrument_stems']),
          ],
          if (result == null && status == 'queued')
            const Padding(padding: EdgeInsets.only(top: 10), child: Text('Esperando al motor de análisis configurado en el servidor.', style: TextStyle(color: Colors.white38))),
        ],
      ),
    );
  }
}
