part of 'vbx_editor_app.dart';

extension _VbxEditorAppSearch on _VbxEditorAppState {
  void _updateSearchMatches() {
    final tab = _currentTab;

    if (tab == null) {
      _searchMatches = [];
      _searchMatchIndex = -1;
      return;
    }

    final searchText = _searchController.text;

    if (searchText.isEmpty) {
      _searchMatches = [];
      _searchMatchIndex = -1;
      return;
    }

    final text = tab.controller.text;
    if (_replaceAllResultTab != null) {
      final isUnchangedReplaceAllResult =
          identical(_replaceAllResultTab, tab) &&
          _replaceAllResultSearch == searchText &&
          _replaceAllResultReplacement == _replaceController.text &&
          _replaceAllResultText == text;
      if (isUnchangedReplaceAllResult) {
        _searchMatches = [];
        _searchMatchIndex = -1;
        return;
      }
      _clearReplaceAllResult();
    }

    final matches = <int>[];

    var index = 0;

    while (index < text.length) {
      final found = text.indexOf(searchText, index);

      if (found == -1) {
        break;
      }

      matches.add(found);
      index = found + searchText.length;
    }

    _searchMatches = matches;

    if (_searchMatches.isEmpty) {
      _searchMatchIndex = -1;
      return;
    }

    // Aktuelle Cursorposition möglichst berücksichtigen.
    final cursor = tab.controller.selection.baseOffset;

    var selected = _searchMatches.indexWhere((match) => match >= cursor);

    if (selected == -1) {
      selected = 0;
    }

    _searchMatchIndex = selected;
  }

  void _openSearch() {
    final tab = _currentTab;
    if (tab != null) {
      final selection = tab.controller.selection;
      final text = tab.controller.text;
      if (!selection.isCollapsed &&
          selection.start >= 0 &&
          selection.end <= text.length) {
        final selectedText = text.substring(selection.start, selection.end);
        _searchController.value = TextEditingValue(
          text: selectedText,
          selection: TextSelection.collapsed(offset: selectedText.length),
        );
      }
    }

    setState(() {
      _searchVisible = true;
      _updateSearchMatches();
    });
  }

  void _toggleReplace() {
    setState(() {
      _replaceVisible = !_replaceVisible;
      _searchVisible = true;
    });
  }

  void _closeSearch() {
    setState(() {
      _searchVisible = false;
      _replaceVisible = false;
      _searchController.clear();
      _replaceController.clear();
    });
  }

  void _findNext() {
    final tab = _currentTab;

    if (tab == null || _searchController.text.isEmpty) {
      return;
    }

    _updateSearchMatches();

    if (_searchMatches.isEmpty) {
      return;
    }

    final selection = tab.controller.selection;
    final from = selection.isCollapsed ? selection.baseOffset : selection.end;
    _searchMatchIndex = _searchMatches.indexWhere((match) => match >= from);
    if (_searchMatchIndex == -1) _searchMatchIndex = 0;

    _selectCurrentSearchMatch();
  }

  void _findPrevious() {
    final tab = _currentTab;

    if (tab == null || _searchController.text.isEmpty) {
      return;
    }

    _updateSearchMatches();

    if (_searchMatches.isEmpty) {
      return;
    }

    final selection = tab.controller.selection;
    final from = selection.isCollapsed ? selection.baseOffset : selection.start;
    _searchMatchIndex = -1;
    for (var i = _searchMatches.length - 1; i >= 0; i--) {
      if (_searchMatches[i] < from) {
        _searchMatchIndex = i;
        break;
      }
    }
    if (_searchMatchIndex == -1) _searchMatchIndex = _searchMatches.length - 1;

    _selectCurrentSearchMatch();
  }

  void _selectCurrentSearchMatch() {
    final tab = _currentTab;
    if (tab == null) {
      return;
    }

    final searchText = _searchController.text;
    if (searchText.isEmpty) {
      return;
    }

    if (_searchMatches.isEmpty ||
        _searchMatchIndex < 0 ||
        _searchMatchIndex >= _searchMatches.length) {
      return;
    }

    final index = _searchMatches[_searchMatchIndex];

    tab.controller.selection = TextSelection(
      baseOffset: index,
      extentOffset: index + searchText.length,
    );

    tab.focusNode.requestFocus();
  }

  void _replaceCurrent() {
    final tab = _currentTab;
    final searchText = _searchController.text;
    if (tab == null || searchText.isEmpty) return;

    final selection = tab.controller.selection;
    final text = tab.controller.text;
    final selectedMatches = !selection.isCollapsed &&
        selection.start >= 0 &&
        selection.end <= text.length &&
        text.substring(selection.start, selection.end) == searchText;

    if (!selectedMatches) {
      _updateSearchMatches();
      if (_searchMatches.isEmpty) return;
      _searchMatchIndex = _searchMatches.indexWhere((match) => match >= selection.baseOffset);
      if (_searchMatchIndex == -1) _searchMatchIndex = 0;
      _selectCurrentSearchMatch();
    }

    final current = tab.controller.selection;
    if (current.isCollapsed || current.end > tab.controller.text.length) return;
    final replacement = _replaceController.text;
    tab.controller.value = tab.controller.value.copyWith(
      text: tab.controller.text.replaceRange(current.start, current.end, replacement),
      selection: TextSelection.collapsed(offset: current.start + replacement.length),
      composing: TextRange.empty,
    );
    setState(_updateSearchMatches);
  }

  void _replaceAll() {
    final tab = _currentTab;
    final searchText = _searchController.text;
    if (tab == null || searchText.isEmpty) return;

    _updateSearchMatches();
    if (_searchMatches.isEmpty) return;

    final text = tab.controller.text;
    final replacement = _replaceController.text;
    if (!text.contains(searchText) || replacement == searchText) return;

    final cursor = tab.controller.selection.baseOffset;
    final beforeCursor = text.substring(0, cursor.clamp(0, text.length).toInt());
    final newBeforeCursor = beforeCursor.replaceAll(searchText, replacement);
    final newText = text.replaceAll(searchText, replacement);
    tab.controller.value = tab.controller.value.copyWith(
      text: newText,
      selection: TextSelection.collapsed(offset: newBeforeCursor.length),
      composing: TextRange.empty,
    );
    _replaceAllResultTab = tab;
    _replaceAllResultSearch = searchText;
    _replaceAllResultReplacement = replacement;
    _replaceAllResultText = newText;
    setState(_updateSearchMatches);
  }

  void _clearReplaceAllResult() {
    _replaceAllResultTab = null;
    _replaceAllResultSearch = null;
    _replaceAllResultReplacement = null;
    _replaceAllResultText = null;
  }
}
