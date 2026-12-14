import 'package:flutter/material.dart';
import '../constants/app_constants.dart';

/// Keeps the current cards visible while fetching the next page near the bottom.
class PaginatedGrid extends StatefulWidget {
  const PaginatedGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.hasMore,
    required this.loadMore,
  });
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final bool Function() hasMore;
  final Future<void> Function() loadMore;

  @override
  State<PaginatedGrid> createState() => _PaginatedGridState();
}

class _PaginatedGridState extends State<PaginatedGrid> {
  final _controller = ScrollController();
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_check);
    _scheduleCheck();
  }

  @override
  void didUpdateWidget(covariant PaginatedGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleCheck();
  }

  void _scheduleCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _check();
    });
  }

  void _check() {
    if (_controller.hasClients &&
        _controller.position.extentAfter < 500 &&
        !_loading &&
        _error == null &&
        widget.hasMore()) {
      _load();
    }
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.loadMore();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
        _scheduleCheck();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: GridView.builder(
          controller: _controller,
          padding: const EdgeInsets.all(AppConstants.spacingS),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: AppConstants.gridCrossAxisCount,
            childAspectRatio: AppConstants.gridChildAspectRatio,
            crossAxisSpacing: AppConstants.gridSpacing,
            mainAxisSpacing: AppConstants.gridSpacing,
          ),
          itemCount: widget.itemCount,
          itemBuilder: widget.itemBuilder,
        ),
      ),
      if (_loading)
        const Padding(
          padding: EdgeInsets.all(8),
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      if (_error != null)
        TextButton(
          onPressed: _load,
          child: const Text('Could not load more. Retry'),
        ),
    ],
  );
}
