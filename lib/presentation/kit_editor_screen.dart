import 'package:flutter/widgets.dart';
import 'package:kit_check/domain/models.dart';
import 'package:kit_check/persistence/kit_check_repository.dart';
import 'package:material_ui/material_ui.dart';

class KitEditorScreen extends StatefulWidget {
  const KitEditorScreen({super.key, required this.repository, this.kit});

  final KitCheckRepository repository;
  final KitTemplate? kit;

  @override
  State<KitEditorScreen> createState() => _KitEditorScreenState();
}

class _KitEditorScreenState extends State<KitEditorScreen> {
  late final TextEditingController _nameController;
  final TextEditingController _newItemController = TextEditingController();
  late final List<_KitItemDraft> _items;
  bool _isBusy = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.kit?.name ?? '');
    _items = <_KitItemDraft>[
      for (final item in widget.kit?.items ?? const <KitItemTemplate>[])
        _KitItemDraft.fromTemplate(item),
    ];
  }

  @override
  void dispose() {
    _nameController.dispose();
    _newItemController.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  void _addItem() {
    final name = _newItemController.text.trim();
    if (name.isEmpty) {
      return;
    }
    setState(() {
      _items.add(_KitItemDraft(name: name));
      _newItemController.clear();
    });
  }

  void _removeItem(int index) {
    setState(() {
      _items.removeAt(index).dispose();
    });
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorMessage = 'Enter a kit name.');
      return;
    }
    if (_items.isEmpty) {
      setState(() => _errorMessage = 'Add at least one item to the kit.');
      return;
    }
    if (_items.any((item) => item.controller.text.trim().isEmpty)) {
      setState(() => _errorMessage = 'Item names cannot be empty.');
      return;
    }

    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final existing = widget.kit;
      final savedIdentity = existing ?? await widget.repository.createKit(name);
      final timestamp = DateTime.now().microsecondsSinceEpoch;
      final updated = KitTemplate(
        id: savedIdentity.id,
        name: name,
        categories: existing?.categories ?? const <KitCategory>[],
        isArchived: existing?.isArchived ?? false,
        items: <KitItemTemplate>[
          for (var index = 0; index < _items.length; index += 1)
            _items[index].toTemplate(
              id:
                  _items[index].id ??
                  ItemId('${savedIdentity.id.value}-item-$timestamp-$index'),
              sortOrder: index,
            ),
        ],
      );
      try {
        await widget.repository.saveKit(updated);
      } catch (error) {
        if (existing == null) {
          try {
            await widget.repository.deleteKit(savedIdentity.id);
          } catch (cleanupError) {
            throw StateError(
              'Save failed: $error. Could not remove the incomplete kit: '
              '$cleanupError',
            );
          }
        }
        rethrow;
      }
      if (mounted) {
        Navigator.of(context).pop(updated);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = 'Could not save kit: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.kit != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit kit' : 'New kit'),
        actions: <Widget>[
          TextButton(
            key: const ValueKey('save-kit-button'),
            onPressed: _isBusy ? null : _save,
            child: Text(_isBusy ? 'Saving…' : 'Save'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: <Widget>[
          TextField(
            key: const ValueKey('kit-editor-name-field'),
            controller: _nameController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Kit name',
            ),
          ),
          const SizedBox(height: 20),
          Text('Items', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          for (var index = 0; index < _items.length; index += 1)
            _buildItemEditor(index),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  key: const ValueKey('new-kit-item-field'),
                  controller: _newItemController,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addItem(),
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: 'Add an item',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                key: const ValueKey('add-kit-item-button'),
                onPressed: _isBusy ? null : _addItem,
                child: const Text('Add'),
              ),
            ],
          ),
          if (_errorMessage != null) ...<Widget>[
            const SizedBox(height: 16),
            Semantics(
              label: 'Kit editor error',
              child: Text(
                _errorMessage!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            key: const ValueKey('save-kit-bottom-button'),
            onPressed: _isBusy ? null : _save,
            child: Text(_isBusy ? 'Saving…' : 'Save kit'),
          ),
        ],
      ),
    );
  }

  Widget _buildItemEditor(int index) {
    final item = _items[index];
    return Card(
      key: ValueKey<String>('kit-item-editor-$index'),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    key: ValueKey<String>('kit-item-name-$index'),
                    controller: item.controller,
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      labelText: 'Item ${index + 1}',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove item ${index + 1}',
                  onPressed: _isBusy ? null : () => _removeItem(index),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            CheckboxListTile(
              key: ValueKey<String>('kit-item-acquire-$index'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Needs to be acquired'),
              value: item.needsAcquire,
              onChanged: _isBusy
                  ? null
                  : (value) =>
                        setState(() => item.needsAcquire = value ?? false),
            ),
          ],
        ),
      ),
    );
  }
}

class _KitItemDraft {
  _KitItemDraft({
    this.id,
    required String name,
    this.quantity,
    this.note,
    this.categoryId,
    this.needsAcquire = false,
  }) : controller = TextEditingController(text: name);

  factory _KitItemDraft.fromTemplate(KitItemTemplate item) {
    return _KitItemDraft(
      id: item.id,
      name: item.name,
      quantity: item.quantity,
      note: item.note,
      categoryId: item.categoryId,
      needsAcquire: item.needsAcquire,
    );
  }

  final ItemId? id;
  final int? quantity;
  final String? note;
  final CategoryId? categoryId;
  final TextEditingController controller;
  bool needsAcquire;

  KitItemTemplate toTemplate({required ItemId id, required int sortOrder}) {
    return KitItemTemplate(
      id: id,
      name: controller.text,
      quantity: quantity,
      note: note,
      categoryId: categoryId,
      needsAcquire: needsAcquire,
      sortOrder: sortOrder,
    );
  }

  void dispose() => controller.dispose();
}
