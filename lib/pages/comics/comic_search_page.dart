import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_catalog_cubit.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_grid_delegate.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/widgets/source_access_recovery.dart';

import 'comic_routes.dart';

class ComicSearchPage extends StatefulWidget {
  const ComicSearchPage({super.key, required this.repository});

  final ComicRepository repository;

  @override
  State<ComicSearchPage> createState() => _ComicSearchPageState();
}

class _ComicSearchPageState extends State<ComicSearchPage> {
  late final ComicSearchCubit _cubit;
  final _controller = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _cubit = ComicSearchCubit(widget.repository);
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 280) {
      unawaited(_cubit.loadMore());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    unawaited(_cubit.close());
    super.dispose();
  }

  void _submit(String text) {
    unawaited(_cubit.search(text));
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return BlocProvider.value(
      value: _cubit,
      child: IosTopBarScaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !apple,
          leadingWidth: apple ? 60 : null,
          leading:
              apple
                  ? Padding(
                    padding: const EdgeInsetsDirectional.only(start: 16),
                    child: Center(
                      child: IosReaderBackButton(
                        onPressed: () => Navigator.maybePop(context),
                      ),
                    ),
                  )
                  : null,
          title: TextField(
            controller: _controller,
            textInputAction: TextInputAction.search,
            autofocus: true,
            decoration: InputDecoration(
              hintText: '搜索拷贝漫画...',
              border: InputBorder.none,
              suffixIcon:
                  _controller.text.isNotEmpty
                      ? IconButton(
                        tooltip: '清空',
                        onPressed: () {
                          _controller.clear();
                          setState(() {});
                          unawaited(_cubit.search(''));
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      )
                      : null,
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: _submit,
          ),
          actions: [
            IconButton(
              tooltip: '搜索',
              onPressed: () => _submit(_controller.text),
              icon: Icon(apple ? CupertinoIcons.search : Icons.search_rounded),
            ),
          ],
        ),
        body: BlocBuilder<ComicSearchCubit, ComicSearchState>(
          builder: (context, state) {
            if (state.query.isEmpty) {
              return const Center(child: Text('输入漫画名或作者进行搜索'));
            }
            if (state.loading && state.items.isEmpty) {
              return Center(
                child:
                    apple
                        ? const CupertinoActivityIndicator()
                        : const CircularProgressIndicator(),
              );
            }
            if (state.error != null && state.items.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SourceAccessRecoveryCard(
                    error: state.error,
                    broker: widget.repository.verification,
                    onRetry: () => _cubit.search(state.query),
                  ),
                ),
              );
            }
            if (state.items.isEmpty) {
              return const Center(child: Text('未找到相关漫画'));
            }
            return CustomScrollView(
              controller: _scrollController,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.all(12),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final comic = state.items[index];
                        return ComicCoverCard(
                          comic: comic,
                          onTap:
                              (heroTag) => openComicDetail(
                                context,
                                repository: widget.repository,
                                comic: comic,
                                heroTag: heroTag,
                              ),
                          onTapFlight:
                              (flight, heroTag) => openComicDetail(
                                context,
                                repository: widget.repository,
                                comic: comic,
                                heroTag: heroTag,
                                coverFlight: flight,
                              ),
                        );
                      },
                      childCount: state.items.length,
                    ),
                    gridDelegate: const BookGridDelegate(
                      preferredCardWidth: 160,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 12,
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 24, top: 8),
                    child: Center(
                      child:
                          state.loadingMore
                              ? (apple
                                  ? const CupertinoActivityIndicator()
                                  : const CircularProgressIndicator())
                              : state.hasMore
                              ? OutlinedButton(
                                onPressed: () => unawaited(_cubit.loadMore()),
                                child: const Text('加载更多'),
                              )
                              : Text(
                                '已显示全部 ${state.items.length} 条结果',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
