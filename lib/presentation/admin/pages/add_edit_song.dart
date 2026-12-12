import 'package:spotify/shared/widgets/music_ui.dart';
import 'package:spotify/presentation/admin/admin_gate.dart';
import 'package:spotify/domain/entities/admin_media.dart';
import 'package:spotify/data/services/admin_workspace_service.dart';
import 'dart:ui' as ui;
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:spotify/presentation/catalog/catalog_admin.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/domain/repositories/catalog_repository.dart';
import 'package:just_audio/just_audio.dart';
import 'package:spotify/core/theme/app_colors.dart';
import 'package:spotify/data/models/song_request.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/usecases/admin/add_song_usecase.dart';
import 'package:spotify/domain/usecases/admin/update_song_usecase.dart';
import 'package:spotify/domain/usecases/admin/upload_song_file_usecase.dart';
import 'package:spotify/domain/usecases/admin/upload_cover_image_usecase.dart';
import 'package:spotify/domain/usecases/admin/upload_lyrics_file_usecase.dart';
import 'package:spotify/service_locator.dart';
import 'package:spotify/shared/widgets/basic_app_bar.dart';
import 'package:spotify/shared/widgets/basic_app_button.dart';

class AddEditSongPage extends StatefulWidget {
  final SongEntity? song;

  const AddEditSongPage({super.key, this.song});

  @override
  State<AddEditSongPage> createState() => _GuardedEditorState();
}

class _GuardedEditorState extends State<AddEditSongPage> {
  @override
  Widget build(BuildContext context) =>
      AdminGate(child: _SongEditor(song: widget.song));
}

class _SongEditor extends StatefulWidget {
  final SongEntity? song;
  const _SongEditor({this.song});
  @override
  State<_SongEditor> createState() => _AddEditSongPageState();
}

class _AddEditSongPageState extends State<_SongEditor> {
  final _formKey = GlobalKey<FormState>();
  SongCatalogSelection? _catalog;
  late TextEditingController _titleController;
  late TextEditingController _artistController;
  late TextEditingController _genreController;
  late DateTime _releaseDate;
  bool _isLoading = false;
  bool _saveUncertain = false;
  bool _isUploading = false;
  bool _isDetectingDuration = false;
  bool _picking = false;
  String _stage = 'Preparing files';
  bool get locked =>
      _isLoading || _isUploading || _isDetectingDuration || _picking;

  // Audio file upload
  Uint8List? _selectedFileBytes;
  String? _selectedFileName;
  String? _uploadedUrl;

  // Cover image upload
  Uint8List? _selectedCoverBytes;
  String? _selectedCoverName;
  String? _uploadedCoverUrl;

  // Lyrics file upload
  Uint8List? _selectedLyricsBytes;
  String? _selectedLyricsName;
  String? _uploadedLyricsUrl;

  // Duration (auto-detected)
  Duration? _detectedDuration;

  bool get isEditing => widget.song != null;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.song?.title ?? '');
    _artistController = TextEditingController(text: widget.song?.artist ?? '');
    _genreController = TextEditingController(text: widget.song?.genre ?? '');
    _releaseDate = widget.song?.releaseDate ?? DateTime.now();
    _uploadedUrl = widget.song?.url;
    _uploadedCoverUrl = widget.song?.coverUrl;
    _uploadedLyricsUrl = widget.song?.lyricsUrl;
    if (widget.song != null) {
      _detectedDuration = Duration(seconds: widget.song!.duration.toInt());
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _genreController.dispose();
    super.dispose();
  }

  Future<void> _pickAudioFile() async {
    if (locked) return;
    _picking = true;
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.audio,
        allowMultiple: false,
        withData: true,
      );

      if (!mounted) return;
      if (result != null && result.files.single.bytes != null) {
        final error = AdminMedia.validate(
            'audio', result.files.single.name, result.files.single.bytes!);
        if (error != null) {
          _showSnackBar(error, isError: true);
          return;
        }
        setState(() {
          _selectedFileBytes = result.files.single.bytes;
          _selectedFileName = result.files.single.name;
          _uploadedUrl = null;
          _detectedDuration = null;
        });

        await _detectDuration();
      }
    } catch (_) {
      _showSnackBar('Could not read the selected audio file.', isError: true);
    } finally {
      _picking = false;
    }
  }

  Future<void> _pickCoverImage() async {
    if (locked) return;
    _picking = true;
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        withData: true,
      );

      if (!mounted) return;
      if (result != null && result.files.single.bytes != null) {
        final error = AdminMedia.validate(
            'cover', result.files.single.name, result.files.single.bytes!);
        if (error != null) {
          _showSnackBar(error, isError: true);
          return;
        }
        final codec =
            await ui.instantiateImageCodec(result.files.single.bytes!);
        final frame = await codec.getNextFrame();
        final pixels = frame.image.width * frame.image.height;
        frame.image.dispose();
        codec.dispose();
        if (!mounted) return;
        if (pixels > 16000000) {
          _showSnackBar('Cover must have at most 16 megapixels.',
              isError: true);
          return;
        }
        setState(() {
          _selectedCoverBytes = result.files.single.bytes;
          _selectedCoverName = result.files.single.name;
          _uploadedCoverUrl = null;
        });
      }
    } catch (_) {
      _showSnackBar('Could not decode this image.', isError: true);
    } finally {
      _picking = false;
    }
  }

  Future<void> _pickLyricsFile() async {
    if (locked) return;
    _picking = true;
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['lrc'],
        allowMultiple: false,
        withData: true,
      );

      if (!mounted) return;
      if (result != null && result.files.single.bytes != null) {
        final error = AdminMedia.validate(
            'lyrics', result.files.single.name, result.files.single.bytes!);
        if (error != null) {
          _showSnackBar(error, isError: true);
          return;
        }
        setState(() {
          _selectedLyricsBytes = result.files.single.bytes;
          _selectedLyricsName = result.files.single.name;
          _uploadedLyricsUrl = null;
        });
      }
    } catch (_) {
      _showSnackBar('Could not read this lyrics file.', isError: true);
    } finally {
      _picking = false;
    }
  }

  Future<void> _detectDuration() async {
    if (_selectedFileBytes == null) return;

    setState(() => _isDetectingDuration = true);
    final player = AudioPlayer();
    try {
      final audioSource = AudioSource.uri(Uri.dataFromBytes(_selectedFileBytes!,
          mimeType: AdminMedia.mime(_selectedFileName!)));
      final duration = await player
          .setAudioSource(audioSource)
          .timeout(const Duration(seconds: 20));

      if (mounted &&
          duration != null &&
          duration.inSeconds > 0 &&
          duration.inHours < 4) {
        setState(() => _detectedDuration = duration);
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar('Could not read audio duration. Try MP3, WAV or M4A.',
            isError: true);
      }
    } finally {
      await player.dispose();
      if (mounted) setState(() => _isDetectingDuration = false);
    }
  }

  Future<String?> _uploadAudioFile() async {
    if (_selectedFileBytes == null) return _uploadedUrl;

    var result = await sl<UploadSongFileUseCase>().call(
      fileBytes: _selectedFileBytes!,
      fileName: _selectedFileName!,
    );

    return result.fold(
      (error) {
        _showSnackBar(error, isError: true);
        return null;
      },
      (url) {
        return url;
      },
    );
  }

  Future<String?> _uploadCoverImage() async {
    if (_selectedCoverBytes == null) return _uploadedCoverUrl;

    var result = await sl<UploadCoverImageUseCase>().call(
      fileBytes: _selectedCoverBytes!,
      fileName: _selectedCoverName!,
    );

    return result.fold(
      (error) {
        _showSnackBar(error, isError: true);
        return null;
      },
      (url) {
        return url;
      },
    );
  }

  Future<String?> _uploadLyricsFile() async {
    if (_selectedLyricsBytes == null) return _uploadedLyricsUrl;

    var result = await sl<UploadLyricsFileUseCase>().call(
      fileBytes: _selectedLyricsBytes!,
      fileName: _selectedLyricsName!,
    );

    return result.fold(
      (error) {
        _showSnackBar(error, isError: true);
        return null;
      },
      (url) {
        return url;
      },
    );
  }

  Future<void> _selectDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _releaseDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(primary: AppColors.primary),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _releaseDate) {
      setState(() => _releaseDate = picked);
    }
  }

  Future<void> _save() async {
    if (_isLoading || _saveUncertain) {
      if (_saveUncertain) {
        _showSnackBar(
            'Save status unknown. Return to Dashboard and refresh before retrying.',
            isError: true);
      }
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    if (_catalog?.error != null) {
      _showSnackBar(_catalog!.error!, isError: true);
      return;
    }
    if (!isEditing && _selectedFileBytes == null && _uploadedUrl == null) {
      _showSnackBar('Please select an audio file', isError: true);
      return;
    }
    if (locked ||
        _detectedDuration == null ||
        _detectedDuration!.inSeconds <= 0) {
      _showSnackBar('Could not detect duration. Try another audio file.',
          isError: true);
      return;
    }
    setState(() => _isLoading = _isUploading = true);
    final staged = <String>[];
    var committed = false;
    final saveOwner = sl<AdminWorkspaceService>().owner;
    void checkSession() {
      if (!mounted ||
          saveOwner == null ||
          saveOwner != sl<AdminWorkspaceService>().owner) {
        throw StateError('Session changed.');
      }
    }

    try {
      String? audio = _uploadedUrl,
          cover = _uploadedCoverUrl,
          lyrics = _uploadedLyricsUrl;
      if (_selectedFileBytes != null) {
        checkSession();
        if (!mounted) throw StateError('Editor closed.');
        setState(() => _stage = 'Uploading audio');
        audio = await _uploadAudioFile();
        if (audio == null) throw StateError('Audio upload failed.');
        staged.add(audio);
      }
      if (_selectedCoverBytes != null) {
        checkSession();
        if (!mounted) throw StateError('Editor closed.');
        setState(() => _stage = 'Uploading artwork');
        cover = await _uploadCoverImage();
        if (cover == null) throw StateError('Cover upload failed.');
        staged.add(cover);
      }
      if (_selectedLyricsBytes != null) {
        checkSession();
        if (!mounted) throw StateError('Editor closed.');
        setState(() => _stage = 'Uploading lyrics');
        lyrics = await _uploadLyricsFile();
        if (lyrics == null) throw StateError('Lyrics upload failed.');
        staged.add(lyrics);
      }
      if (!mounted) throw StateError('Song editor closed before saving.');
      final duration = _detectedDuration!.inSeconds;
      checkSession();
      setState(() => _stage = 'Saving catalog metadata');
      final result = isEditing
          ? await sl<UpdateSongUseCase>().call(
              params: UpdateSongRequest(
                  catalog: _catalog,
                  id: widget.song!.songId,
                  title: _titleController.text.trim(),
                  artist: _artistController.text.trim(),
                  duration: duration,
                  releaseDate: _releaseDate,
                  url: audio ?? widget.song!.url,
                  coverUrl: cover,
                  lyricsUrl: lyrics,
                  genre: _genreController.text.trim().isEmpty
                      ? null
                      : _genreController.text.trim()))
          : await sl<AddSongUseCase>().call(
              params: CreateSongRequest(
                  catalog: _catalog,
                  title: _titleController.text.trim(),
                  artist: _artistController.text.trim(),
                  duration: duration,
                  releaseDate: _releaseDate,
                  url: audio!,
                  coverUrl: cover,
                  lyricsUrl: lyrics,
                  genre: _genreController.text.trim().isEmpty
                      ? null
                      : _genreController.text.trim()));
      result.fold((error) {
        final message = error.toString();
        _saveUncertain = message.startsWith('Save status unknown.');
        if (mounted) _showSnackBar(message, isError: true);
      }, (_) {
        committed = true;
        if (mounted) {
          _showSnackBar(isEditing
              ? 'Song updated successfully'
              : 'Song added successfully');
          Navigator.pop(context, true);
        }
      });
    } catch (_) {
      if (mounted) {
        _showSnackBar('Song was not saved. Check uploads and try again.',
            isError: true);
      }
    } finally {
      if (!committed && !_saveUncertain && staged.isNotEmpty) {
        // Storage and Postgres have no shared transaction. Retain files for
        // manual review rather than racing a concurrent catalog reference.
        if (mounted) {
          _showSnackBar(
              'Uploaded files retained for manual Storage review. No existing media was removed.');
        }
      }
      if (mounted) setState(() => _isLoading = _isUploading = false);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? Colors.red : AppColors.primary,
      ),
    );
  }

  String _formatDuration(Duration duration) {
    int minutes = duration.inMinutes;
    int seconds = duration.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: BasicAppbar(
        title: Text(
          isEditing ? 'Edit Song' : 'Add Song',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: SingleChildScrollView(
        padding: Ui.page(context),
        child: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 840),
                child: Form(
                  key: _formKey,
                  child: AbsorbPointer(
                      absorbing: locked,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SectionHeader(
                              isEditing
                                  ? 'Refine your release'
                                  : 'Upload your next release',
                              subtitle:
                                  'Native music you have permission to share. MP3/WAV · cover ≤5 MB · UTF-8 LRC optional.'),
                          const SizedBox(height: 24),
                          const Text('1 · Song information'),
                          const SizedBox(height: 16),
                          _buildTextField(
                            controller: _titleController,
                            label: 'Title',
                            icon: Icons.title,
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Please enter a title';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          _buildTextField(
                            controller: _artistController,
                            readOnly: _catalog?.artist != null,
                            label: 'Artist',
                            icon: Icons.person,
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Please enter an artist';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          _buildTextField(
                            controller: _genreController,
                            readOnly: _catalog != null,
                            label: 'Genre (Optional)',
                            icon: Icons.category,
                          ),
                          const SizedBox(height: 16),
                          const Text('2 · Artist, album and genres'),
                          if (sl.isRegistered<CatalogRepository>())
                            SongCatalogFields(
                                song: widget.song,
                                disabled: _isLoading || _isUploading,
                                onChanged: (value) {
                                  if (!mounted) return;
                                  setState(() {
                                    _catalog = value;
                                    if (value?.edited == true) {
                                      if (value!.artist != null) {
                                        _artistController.text =
                                            value.artist!.name;
                                      }
                                      _genreController.text =
                                          value.genres.firstOrNull?.name ?? '';
                                    }
                                  });
                                }),
                          const SizedBox(height: 16),
                          const Text('3 · Audio file'),
                          _buildAudioFilePicker(),
                          const SizedBox(height: 16),
                          _buildDurationDisplay(),
                          const SizedBox(height: 16),
                          const Text('4 · Cover artwork'),
                          _buildCoverImagePicker(),
                          if (_selectedCoverName != null)
                            Text(
                                '$_selectedCoverName · ${_selectedCoverBytes!.length} bytes'),
                          const SizedBox(height: 16),
                          const Text('5 · Lyrics'),
                          _buildLyricsFilePicker(),
                          const SizedBox(height: 16),
                          const SizedBox(height: 16),
                          _buildDatePicker(),
                          const SizedBox(height: 32),
                          const Text('6 · Review and save'),
                          Text(
                              'Title: ${_titleController.text} · Artist: ${_artistController.text}'),
                          const SizedBox(height: 16),
                          _isLoading || _isUploading
                              ? Center(
                                  child: Column(
                                    children: [
                                      const CircularProgressIndicator(
                                          color: AppColors.primary),
                                      const SizedBox(height: 8),
                                      Text(_stage),
                                    ],
                                  ),
                                )
                              : BasicAppButton(
                                  onPressed: _save,
                                  title: isEditing ? 'Update Song' : 'Add Song',
                                ),
                        ],
                      )),
                ))),
      ),
    );
  }

  Widget _buildCoverImagePicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Cover Image',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: _pickCoverImage,
          child: Container(
            width: double.infinity,
            height: 240,
            decoration: BoxDecoration(
              border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(12),
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
            child: _selectedCoverBytes != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      _selectedCoverBytes!,
                      fit: BoxFit.cover,
                      width: double.infinity,
                    ),
                  )
                : _uploadedCoverUrl != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          _uploadedCoverUrl!,
                          fit: BoxFit.cover,
                          width: double.infinity,
                          errorBuilder: (context, error, stackTrace) {
                            return _buildCoverPlaceholder();
                          },
                        ),
                      )
                    : _buildCoverPlaceholder(),
          ),
        ),
      ],
    );
  }

  Widget _buildCoverPlaceholder() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.image, size: 60, color: Colors.grey.shade600),
        const SizedBox(height: 8),
        Text(
          'Tap to select cover image',
          style: TextStyle(color: Colors.grey.shade600),
        ),
      ],
    );
  }

  Widget _buildAudioFilePicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Audio File',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: _pickAudioFile,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  _selectedFileBytes != null || _uploadedUrl != null
                      ? Icons.audio_file
                      : Icons.upload_file,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _selectedFileName ??
                            (_uploadedUrl != null
                                ? 'Current file uploaded'
                                : 'Tap to select audio file'),
                        style: TextStyle(
                          color:
                              _selectedFileBytes != null || _uploadedUrl != null
                                  ? Theme.of(context).colorScheme.onSurface
                                  : Colors.grey,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (_selectedFileBytes != null)
                        Text(
                          '${_selectedFileBytes!.length} bytes · ready to upload',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.primary,
                          ),
                        ),
                      if (_uploadedUrl != null && _selectedFileBytes == null)
                        const Text(
                          'File already uploaded',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.green,
                          ),
                        ),
                    ],
                  ),
                ),
                if (_selectedFileBytes != null)
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.red),
                    onPressed: () {
                      setState(() {
                        _selectedFileBytes = null;
                        _selectedFileName = null;
                        _detectedDuration = null;
                      });
                    },
                  ),
              ],
            ),
          ),
        ),
        if (!isEditing && _selectedFileBytes == null && _uploadedUrl == null)
          const Padding(
            padding: EdgeInsets.only(top: 4, left: 12),
            child: Text(
              'Required for new songs',
              style: TextStyle(fontSize: 12, color: Colors.red),
            ),
          ),
      ],
    );
  }

  Widget _buildLyricsFilePicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Lyrics File (Optional - LRC format)',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: _pickLyricsFile,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  _selectedLyricsBytes != null || _uploadedLyricsUrl != null
                      ? Icons.lyrics
                      : Icons.upload_file,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _selectedLyricsName ??
                            (_uploadedLyricsUrl != null
                                ? 'Lyrics file uploaded'
                                : 'Tap to select lyrics file (.lrc)'),
                        style: TextStyle(
                          color: _selectedLyricsBytes != null ||
                                  _uploadedLyricsUrl != null
                              ? Theme.of(context).colorScheme.onSurface
                              : Colors.grey,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (_selectedLyricsBytes != null)
                        Text(
                          '${_selectedLyricsBytes!.length} bytes · ready to upload',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.primary,
                          ),
                        ),
                      if (_uploadedLyricsUrl != null &&
                          _selectedLyricsBytes == null)
                        const Text(
                          'Lyrics file already uploaded',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.green,
                          ),
                        ),
                    ],
                  ),
                ),
                if (_selectedLyricsBytes != null)
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.red),
                    onPressed: () {
                      setState(() {
                        _selectedLyricsBytes = null;
                        _selectedLyricsName = null;
                      });
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDurationDisplay() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Wrap(
        spacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Icon(Icons.timer, color: AppColors.primary),
          const SizedBox(width: 12),
          if (_isDetectingDuration)
            const Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                ),
                SizedBox(width: 8),
                Text('Detecting duration...'),
              ],
            )
          else if (_detectedDuration != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Duration: ${_formatDuration(_detectedDuration!)}',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                Text(
                  '${_detectedDuration!.inSeconds} seconds (auto-detected)',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            )
          else
            const Text(
              'Duration: Select an audio file',
              style: TextStyle(color: Colors.grey),
            ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    bool readOnly = false,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      onChanged: (_) => setState(() {}),
      readOnly: readOnly,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
      ),
      validator: validator,
    );
  }

  Widget _buildDatePicker() {
    return InkWell(
      onTap: _selectDate,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Release Date',
          prefixIcon: const Icon(Icons.calendar_today),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${_releaseDate.day}/${_releaseDate.month}/${_releaseDate.year}',
            ),
            const Icon(Icons.arrow_drop_down),
          ],
        ),
      ),
    );
  }
}
