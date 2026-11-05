part of 'vbx_editor_app.dart';

extension _VbxEditorAppFiles on _VbxEditorAppState {
  Future<void> _openFolder() async {
    final path = await _fileService.openDirectory();
    if (path == null || !mounted) return;
    setState(() {
      _workspacePath = Directory(path).absolute.path;
      _projectExplorerVisible = true;
    });
  }

  void _createInitialTab() {
    final tab = EditorTab(
      name: _newUntitledName(),
      content: kDefaultTabTemplate,
      highlightConfig: _highlightService.config,
    );

    _attachEditorListener(tab);

    _tabs.add(tab);
  }

  void _newTab() {
    final tab = EditorTab(
      name: _newUntitledName(),
      content: kDefaultTabTemplate,
      highlightConfig: _highlightService.config,
    );

    _attachEditorListener(tab);

    setState(() {
      _tabs.add(tab);
      _activeTab = _tabs.length - 1;
    });
  }

  Future<void> _openFile() async {
    final file = await _fileService.openVbxFile();

    if (file == null) {
      return;
    }

    await _openFilePath(file.path);
  }

  Future<void> _openFilePath(String path) async {
    final file = File(path);

    if (!await file.exists()) {
      return;
    }

    final lower = path.toLowerCase();
    final isKnownExtension = FileService.allowedExtensions.any(
      (ext) => lower.endsWith('.$ext'),
    );

    if (!isKnownExtension) {
      // Endung unbekannt (z.B. "backup.txt.old") -- bevor die Datei
      // abgelehnt wird, den tatsächlichen Inhalt prüfen. Reiner Text
      // wird trotzdem geöffnet, statt sich rein auf die Endung zu
      // verlassen.
      final looksLikeText = await FileService.looksLikeTextFile(file);

      if (!looksLikeText) {
        setState(() {
          _runOutput = 'Dateityp wird nicht unterstützt: ${_fileName(path)}';
        });
        return;
      }
    }

    // Ist die Datei bereits geöffnet?
    final existingIndex = _tabs.indexWhere(
      (tab) =>
          tab.filePath != null &&
          File(tab.filePath!).absolute.path == file.absolute.path,
    );

    if (existingIndex >= 0) {
      setState(() {
        _activeTab = existingIndex;
      });

      return;
    }

    final content = await _fileService.readFile(file);

    final tab = EditorTab(
      name: _fileName(path),
      filePath: path,
      content: content,
      highlightConfig: _highlightService.config,
    );

    _attachEditorListener(tab);

    // Gerade geladene Datei ist noch nicht geändert.
    tab.markSaved();

    final currentTab = _currentTab;

    final isBlankTab =
        currentTab != null &&
        currentTab.filePath == null &&
        !currentTab.modified &&
        (currentTab.controller.text.trim().isEmpty ||
            currentTab.controller.text.trim() == kDefaultTabTemplate.trim());

    if (isBlankTab) {
      currentTab.dispose();

      setState(() {
        _tabs[_activeTab] = tab;
      });
    } else {
      setState(() {
        _tabs.add(tab);
        _activeTab = _tabs.length - 1;
      });
    }
  }

  Future<void> _handleDroppedFiles(List<XFile> files) async {
    for (final file in files) {
      await _openFilePath(file.path);
    }
  }

  void _reindentIfVb(EditorTab tab) {
    final isVb = tab.filePath == null || FileService.isExecutable(tab.filePath);

    if (!isVb) {
      return;
    }

    final reindented = reindentDocument(tab.controller.text);

    if (reindented == tab.controller.text) {
      return;
    }

    tab.controller.value = tab.controller.value.copyWith(
      text: reindented,
      selection: TextSelection.collapsed(offset: reindented.length),
    );
  }

  Future<void> _saveCurrentFile() async {
    final tab = _currentTab;

    if (tab == null || tab.controller.text.trim().isEmpty) {
      return;
    }

    _reindentIfVb(tab);

    final path = await _fileService.saveVbxFile(
      content: tab.controller.text,
      currentPath: tab.filePath,
    );

    if (path == null) {
      return;
    }

    setState(() {
      tab.filePath = path;
      tab.name = _fileName(path);
      tab.markSaved();
    });
  }

  Future<void> _saveCurrentFileAs() async {
    final tab = _currentTab;

    if (tab == null || tab.controller.text.trim().isEmpty) {
      return;
    }

    _reindentIfVb(tab);

    final path = await _fileService.saveVbxFile(
      content: tab.controller.text,
      currentPath: null,
    );

    if (path == null) {
      return;
    }

    setState(() {
      tab.filePath = path;
      tab.name = _fileName(path);
      tab.markSaved();
    });
  }

  Future<void> _reloadCurrentFile() async {
    final tab = _currentTab;

    if (tab == null || tab.filePath == null) {
      return;
    }

    if (tab.modified) {
      final confirmed = await showDialog<bool>(
        context: _navigatorKey.currentContext!,
        builder: (context) {
          return AlertDialog(
            title: const Text('Neu laden'),
            content: Text(
              '${tab.name} enthält ungespeicherte Änderungen. '
              'Diese gehen beim Neuladen verloren. Trotzdem neu laden?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Abbrechen'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Neu laden'),
              ),
            ],
          );
        },
      );

      if (confirmed != true) {
        return;
      }
    }

    final file = File(tab.filePath!);

    if (!await file.exists()) {
      setState(() {
        _runOutput = 'Datei nicht gefunden: ${tab.filePath}';
      });
      return;
    }

    final content = await _fileService.readFile(file);

    if (!mounted) {
      return;
    }

    setState(() {
      tab.setContent(content);
    });
  }

  Future<void> _closeTab(int index) async {
    final tab = _tabs[index];

    if (tab.modified) {
      final result = await showDialog<String>(
        context: _navigatorKey.currentContext!,
        builder: (context) {
          return AlertDialog(
            title: Text('${tab.name} wurde geändert'),
            content: const Text('Möchtest du die Änderungen speichern?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, 'cancel'),
                child: const Text('Abbrechen'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, 'no'),
                child: const Text('Nein'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, 'yes'),
                child: const Text('Ja'),
              ),
            ],
          );
        },
      );

      if (result == null || result == 'cancel') {
        return;
      }

      if (result == 'yes') {
        await _saveTab(tab);

        if (tab.modified) {
          // Speichern wurde abgebrochen (z. B. Speichern-Dialog mit "Abbrechen").
          return;
        }
      }

      // result == 'no' -> Änderungen bewusst verwerfen, einfach weiter.
    }

    final wasLastTab = _tabs.length == 1;

    setState(() {
      tab.dispose();
      _tabs.removeAt(index);

      if (_activeTab > index) {
        _activeTab--;
      } else if (_activeTab >= _tabs.length && _tabs.isNotEmpty) {
        _activeTab = _tabs.length - 1;
      }

      // Tooltip gehörte ggf. zum gerade geschlossenen Tab -- sonst
      // bleibt er über dem jetzt sichtbaren, anderen Tab hängen,
      // obwohl dort gar nichts ausgelöst wurde. Für den neuen aktiven
      // Tab (falls noch einer übrig ist) neu bestimmen, ob dort ein
      // Tooltip passt.
      final newCurrentTab = _currentTab;

      if (newCurrentTab != null) {
        final result = _findSyntaxAndParamForCursor(newCurrentTab);

        _currentSyntaxInfo = result?.info;
        _currentParamIndex = result?.paramIndex ?? 0;
        _activeOpenParenIndex = result?.openParenIndex;
        _dismissedParenIndex = null;

        if (result != null) {
          _updateSyntaxHintOverlay(
            newCurrentTab,
            result.info,
            result.paramIndex,
            newCurrentTab.controller.text,
            result.openParenIndex,
          );
        } else {
          _syntaxHint.hide();
        }
      } else {
        _syntaxHint.hide();
      }
    });

    if (wasLastTab) {
      await _saveSession();
      exit(0);
    }
  }

  Future<void> _saveTab(EditorTab tab) async {
    _reindentIfVb(tab);

    final path = await _fileService.saveVbxFile(
      content: tab.controller.text,
      currentPath: tab.filePath,
    );

    if (path == null) {
      return;
    }

    setState(() {
      tab.filePath = path;
      tab.name = _fileName(path);
      tab.markSaved();
    });
  }

  /// Benennt eine Datei aus dem Explorer um. Gibt den neuen Pfad zurück
  /// oder null, wenn der Vorgang abgebrochen/fehlgeschlagen ist.
  Future<String?> _renameExplorerFile(String path) async {
    final file = File(path);

    if (!await file.exists()) {
      if (mounted) {
        setState(() {
          _runOutput = 'Datei nicht gefunden: $path';
        });
      }
      return null;
    }

    final currentName = _fileName(path);

    final newName = await _promptExplorerFileName(
      title: 'Datei umbenennen',
      initialName: currentName,
    );

    if (newName == null || !mounted) {
      return null;
    }

    final newPath = '${file.parent.path}${Platform.pathSeparator}$newName';

    final oldAbsolute = file.absolute.path;
    final newAbsolute = File(newPath).absolute.path;

    final isSamePath = Platform.isWindows
        ? newAbsolute.toLowerCase() == oldAbsolute.toLowerCase()
        : newAbsolute == oldAbsolute;

    if (!isSamePath &&
        (await File(newPath).exists() || await Directory(newPath).exists())) {
      if (mounted) {
        setState(() {
          _runOutput =
              'Eine Datei oder ein Ordner mit dem Namen "$newName" '
              'existiert bereits.';
        });
      }
      return null;
    }

    try {
      await file.rename(newPath);
    } catch (e) {
      if (mounted) {
        setState(() {
          _runOutput = 'Umbenennen fehlgeschlagen: $e';
        });
      }
      return null;
    }

    if (mounted) {
      setState(() {
        // Falls die Datei im Editor geöffnet ist, muss der Tab auf den
        // neuen Pfad zeigen, damit "Speichern" weiterhin funktioniert.
        for (final tab in _tabs) {
          final tabPath = tab.filePath;

          if (tabPath == null) {
            continue;
          }

          if (File(tabPath).absolute.path == oldAbsolute) {
            tab.filePath = newPath;
            tab.name = newName;
          }
        }
      });
    }

    await _saveSession();

    return newPath;
  }

  /// Löscht eine Datei aus dem Explorer. Gibt true zurück, wenn die
  /// Datei tatsächlich gelöscht wurde.
  Future<bool> _deleteExplorerFile(String path) async {
    final file = File(path);

    if (!await file.exists()) {
      if (mounted) {
        setState(() {
          _runOutput = 'Datei nicht gefunden: $path';
        });
      }
      return false;
    }

    final name = _fileName(path);
    final absolute = file.absolute.path;

    final openTabs = _tabs.where((tab) {
      final tabPath = tab.filePath;

      return tabPath != null && File(tabPath).absolute.path == absolute;
    }).toList();

    final hasUnsavedChanges = openTabs.any((tab) => tab.modified);

    final confirmed = await showDialog<bool>(
      context: _navigatorKey.currentContext!,
      builder: (context) {
        return AlertDialog(
          title: const Text('Datei löschen'),
          content: Text(
            hasUnsavedChanges
                ? '"$name" ist im Editor geöffnet und enthält ungespeicherte '
                      'Änderungen. Diese gehen beim Löschen verloren. '
                      'Datei wirklich löschen?'
                : openTabs.isNotEmpty
                ? '"$name" ist im Editor geöffnet und wird beim Löschen '
                      'geschlossen. Datei wirklich löschen?'
                : 'Möchtest du "$name" wirklich löschen?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Löschen'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) {
      return false;
    }

    try {
      await file.delete();
    } catch (e) {
      if (mounted) {
        setState(() {
          _runOutput = 'Löschen fehlgeschlagen: $e';
        });
      }
      return false;
    }

    if (mounted) {
      setState(() {
        final activeTab = _currentTab;
        final removedTabs = <EditorTab>[];

        _tabs.removeWhere((tab) {
          final tabPath = tab.filePath;

          if (tabPath == null) {
            return false;
          }

          if (File(tabPath).absolute.path != absolute) {
            return false;
          }

          removedTabs.add(tab);
          return true;
        });

        for (final tab in removedTabs) {
          tab.dispose();
        }

        if (removedTabs.isNotEmpty) {
          if (_tabs.isEmpty) {
            _createInitialTab();
            _activeTab = 0;
          } else if (activeTab != null && !removedTabs.contains(activeTab)) {
            final index = _tabs.indexOf(activeTab);

            _activeTab = index >= 0 ? index : _tabs.length - 1;
          } else {
            _activeTab = _activeTab.clamp(0, _tabs.length - 1);
          }

          if (activeTab != null && removedTabs.contains(activeTab)) {
            _currentSyntaxInfo = null;
            _currentParamIndex = 0;
            _activeOpenParenIndex = null;
            _dismissedParenIndex = null;
            _syntaxHint.hide();
          }
        }
      });
    }

    await _saveSession();

    return true;
  }

  /// Fragt nach einem neuen Dateinamen. Gibt null zurück, wenn der
  /// Dialog abgebrochen oder kein anderer Name eingegeben wurde.
  Future<String?> _promptExplorerFileName({
    required String title,
    required String initialName,
  }) async {
    var value = initialName;
    String? errorText;

    return showDialog<String>(
      context: _navigatorKey.currentContext!,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            void submit() {
              final name = value.trim();
              final error = _validateExplorerFileName(name);

              if (error != null) {
                setDialogState(() {
                  errorText = error;
                });
                return;
              }

              Navigator.pop(context, name == initialName ? null : name);
            }

            return AlertDialog(
              title: Text(title),
              content: TextFormField(
                initialValue: initialName,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Dateiname',
                  errorText: errorText,
                ),
                onChanged: (newValue) {
                  value = newValue;

                  if (errorText != null) {
                    setDialogState(() {
                      errorText = null;
                    });
                  }
                },
                onFieldSubmitted: (_) => submit(),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Abbrechen'),
                ),
                FilledButton(
                  onPressed: submit,
                  child: const Text('Umbenennen'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  String? _validateExplorerFileName(String name) {
    if (name.isEmpty) {
      return 'Der Name darf nicht leer sein.';
    }

    if (RegExp(r'[<>:"/\\|?*\x00-\x1F]').hasMatch(name)) {
      return 'Der Name enthält ungültige Zeichen.';
    }

    if (name.endsWith('.') || name.endsWith(' ')) {
      return 'Der Name darf nicht mit einem Punkt oder Leerzeichen enden.';
    }

    if (Platform.isWindows) {
      final baseName = name.split('.').first.toUpperCase();

      if (RegExp(r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$').hasMatch(baseName)) {
        return 'Dieser Name ist unter Windows reserviert.';
      }
    }

    final lower = name.toLowerCase();

    if (!FileService.allowedExtensions.any((ext) => lower.endsWith('.$ext'))) {
      return 'Nicht unterstützte Dateiendung.';
    }

    return null;
  }
}
