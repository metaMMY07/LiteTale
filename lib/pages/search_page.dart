import 'package:wild/l10n/app_strings.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:flutter/material.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/source_website.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/widgets/book_grid_delegate.dart';
import 'package:wild/sources/source_api.dart';
import 'package:wild/services/read_request.dart';
import 'package:wild/services/bili_browser.dart';
import 'package:wild/utils/wenku8_network_error.dart';
import '../widgets/novel_cover_card.dart';
import '../widgets/bili_recovery_button.dart';

typedef NovelSearch =
    Future<PageStatsNovelCover> Function({
      required String searchType,
      required String searchKey,
      required int page,
    });

class SearchPage extends StatefulWidget {
  final String? initialSearchType;
  final String? initialSearchKey;
  final NovelSearch? searcher;
  final Future<List<SearchHistory>> Function()? historyLoader;

  const SearchPage({
    super.key,
    this.initialSearchType,
    this.initialSearchKey,
    this.searcher,
    this.historyLoader,
  });

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _searchController = TextEditingController();
  late String _searchType;
  PageStatsNovelCover? _results;
  List<SearchHistory> _histories = [];
  bool _loading = false;
  Object? _error;
  int _request = 0;
  ReadRequest? _readRequest;
  String _submittedKey = '';
  String _submittedType = '';

  @override
  void initState() {
    super.initState();
    _searchType =
        widget.initialSearchType == 'author' &&
                sourceSupportsAuthorSearch(activeSource.value)
            ? 'author'
            : 'articlename';
    _searchController.text = widget.initialSearchKey ?? '';
    activeSource.addListener(_sourceChanged);
    sourceRevision.addListener(_sourceChanged);
    _loadHistories();
    if (_searchController.text.trim().isNotEmpty) _search();
  }

  @override
  void dispose() {
    activeSource.removeListener(_sourceChanged);
    sourceRevision.removeListener(_sourceChanged);
    _request++;
    _readRequest?.cancel();
    _releaseSearchChallenge();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadHistories() async {
    final source = activeSource.value;
    final revision = sourceRevision.value;
    try {
      final values = await (widget.historyLoader ?? searchHistories)();
      if (mounted &&
          source == activeSource.value &&
          revision == sourceRevision.value) {
        setState(() => _histories = values);
      }
    } catch (_) {}
  }

  void _sourceChanged() {
    _searchController.clear();
    _searchType = 'articlename';
    _histories = [];
    _resetQuery();
    _loadHistories();
  }

  void _resetQuery() {
    _request++;
    _readRequest?.cancel();
    _releaseSearchChallenge();
    setState(() {
      _loading = false;
      _results = null;
      _error = null;
    });
  }

  void _releaseSearchChallenge() {
    final error = _error;
    if (error is BiliSiteVerificationRequired && error.isSearchVerification) {
      BiliBrowserSession.instance.releaseHeldSearch(error, unclaimedOnly: true);
    }
  }

  Future<void> _search({
    bool more = false,
    bool openSearchVerification = true,
  }) async {
    final key = _searchController.text.trim();
    if (key.isEmpty) {
      _resetQuery();
      return;
    }
    if (more &&
        (_loading ||
            _results == null ||
            _results!.currentPage >= _results!.maxPage ||
            key != _submittedKey ||
            _searchType != _submittedType)) {
      return;
    }
    final type = _searchType;
    if (!more && _loading && key == _submittedKey && type == _submittedType) {
      return;
    }
    final page = more ? _results!.currentPage + 1 : 1;
    final request = ++_request;
    _readRequest?.cancel();
    _releaseSearchChallenge();
    final readRequest =
        _readRequest =
            page == 1 && activeSource.value == SourceId.bili
                ? BiliSearchRequest()
                : ReadRequest();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _loading = true;
      _error = null;
      if (!more) _results = null;
      _submittedKey = key;
      _submittedType = type;
    });
    try {
      final result = await ReadRequest.run(
        readRequest,
        () => readRequest
            .wait(
              (widget.searcher ?? search)(
                searchType: type,
                searchKey: key,
                page: page,
              ),
            )
            .timeout(
              const Duration(seconds: 135),
              onTimeout: () {
                final error = Exception('搜索超时，请检查网络后重试');
                readRequest.cancel(error);
                throw error;
              },
            ),
      );
      if (!mounted || request != _request) return;
      setState(() {
        final records =
            more ? [..._results!.records, ...result.records] : result.records;
        final seen = <String>{};
        _results = PageStatsNovelCover(
          currentPage: result.currentPage,
          maxPage: result.maxPage,
          records: records.where((book) => seen.add(book.aid)).toList(),
        );
        _loading = false;
      });
      _loadHistories();
    } catch (e) {
      if (!mounted || request != _request) {
        if (e is BiliSiteVerificationRequired && e.isSearchVerification) {
          BiliBrowserSession.instance.releaseHeldSearch(e, unclaimedOnly: true);
        }
        return;
      }
      setState(() {
        _loading = false;
        _error = e;
      });
      if (openSearchVerification &&
          e is BiliSiteVerificationRequired &&
          e.isSearchVerification &&
          (!e.manualSearch ||
              (readRequest is BiliSearchRequest &&
                  readRequest.openOriginalPage)) &&
          e.searchKeyword == key &&
          ModalRoute.of(context)?.isCurrent == true) {
        final verified = await openBiliVerification(
          context,
          e,
        ).catchError((Object _) => false);
        if (verified &&
            mounted &&
            request == _request &&
            _searchController.text.trim() == key &&
            _searchType == type) {
          await _search(more: more, openSearchVerification: false);
        }
      }
    }
  }

  Widget _body() {
    if (_loading && _results == null) {
      final request = _readRequest;
      return SourceLoadingIndicator(
        source: activeSource.value,
        requestKey: _request,
        message:
            request is BiliSearchRequest && request.openOriginalPage
                ? context.ui('正在打开原站…')
                : context.ui('正在搜索，请稍候…'),
        action:
            request is BiliSearchRequest
                ? AppButton.outlinedIcon(
                  onPressed:
                      request.openOriginalPage
                          ? null
                          : () =>
                              setState(() => request.openOriginalPage = true),
                  icon: const Icon(Icons.open_in_browser_rounded),
                  label: Text(context.ui('在应用内继续搜索')),
                )
                : null,
      );
    }
    if (_error != null && _results == null) {
      if (_error case final BiliSiteVerificationRequired request
          when request.manualSearch) {
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(context.ui('可在原站页面继续本次搜索')),
                const SizedBox(height: 12),
                BiliRecoveryButton(
                  error: request,
                  source: activeSource.value,
                  onRecovered: () => _search(openSearchVerification: false),
                ),
              ],
            ),
          ),
        );
      }
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off_rounded, size: 40),
              const SizedBox(height: 16),
              Text(context.ui('搜索未完成')),
              const SizedBox(height: 8),
              Text(
                activeSource.value == SourceId.wenku8
                    ? wenku8ReadErrorMessage(_error)
                    : _error.toString(),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              SourceErrorActions(
                source: activeSource.value,
                readError: _error,
                onReload: _search,
                onVerified: () => _search(openSearchVerification: false),
              ),
            ],
          ),
        ),
      );
    }
    if (_results != null) {
      if (_results!.records.isEmpty &&
          !sourceUsesCatalogSearch(activeSource.value)) {
        return AppEmptyState(
          icon: Icons.search_off_rounded,
          message: context.ui('没有找到相关书籍，试试其他关键词'),
        );
      }
      return Column(
        children: [
          if (sourceUsesCatalogSearch(activeSource.value))
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                '${context.uiFormat('已查找目录第 {0} 页 · {1} 本匹配', [_results!.currentPage, _results!.records.length])}\n'
                '${_results!.currentPage < _results!.maxPage ? context.ui('可继续查找后续目录') : context.ui('已到目录末页')}',
                textAlign: TextAlign.center,
              ),
            ),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (!sourceUsesCatalogSearch(activeSource.value) &&
                    notification is ScrollEndNotification &&
                    notification.metrics.extentAfter < 200 &&
                    _error == null) {
                  _search(more: true);
                }
                return false;
              },
              child: GridView.builder(
                key: ValueKey('$_submittedType:$_submittedKey'),
                padding: const EdgeInsets.all(12),
                gridDelegate: const BookGridDelegate(
                  childAspectRatio: 207 / 307,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: _results!.records.length,
                itemBuilder:
                    (context, i) => NovelCoverCard(novel: _results!.records[i]),
              ),
            ),
          ),
          if (_loading)
            SourceLoadingIndicator(
              source: activeSource.value,
              requestKey: _request,
              size: 24,
              centered: false,
            ),
          BiliRecoveryButton(
            error: _error,
            source: activeSource.value,
            onRecovered:
                () => _search(more: true, openSearchVerification: false),
          ),
          if (!_loading && _results!.currentPage < _results!.maxPage)
            AppButton.text(
              onPressed: () => _search(more: true),
              child: Text(
                _error == null
                    ? (sourceUsesCatalogSearch(activeSource.value)
                        ? context.ui('继续查找下一页目录')
                        : context.ui('加载更多'))
                    : context.ui('加载失败，点击重试'),
              ),
            ),
        ],
      );
    }
    if (_searchController.text.trim().isEmpty && _histories.isNotEmpty) {
      if (usesMaterialYou) {
        final colors = Theme.of(context).colorScheme;
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          itemCount: _histories.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final history = _histories[i];
            return Material(
              color: materialRaisedSurface(colors),
              borderRadius: BorderRadius.circular(materialControlRadius),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    history.searchType == 'author'
                        ? Icons.person_outline_rounded
                        : Icons.history_rounded,
                    size: 19,
                    color: colors.onSecondaryContainer,
                  ),
                ),
                title: Text(history.searchKey),
                subtitle: Text(
                  history.searchType == 'author'
                      ? context.ui('作者搜索')
                      : context.ui('书名搜索'),
                ),
                trailing: Icon(
                  Icons.north_west_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                onTap: () {
                  _searchController.text = history.searchKey;
                  _searchType = history.searchType;
                  _search();
                },
              ),
            );
          },
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _histories.length,
        itemBuilder: (context, i) {
          final history = _histories[i];
          return ListTile(
            leading: Icon(
              history.searchType == 'author'
                  ? Icons.person_outline
                  : Icons.history,
            ),
            title: Text(history.searchKey),
            subtitle: Text(
              history.searchType == 'author'
                  ? context.ui('作者搜索')
                  : context.ui('书名搜索'),
            ),
            onTap: () {
              _searchController.text = history.searchKey;
              _searchType = history.searchType;
              _search();
            },
          );
        },
      );
    }
    return AppEmptyState(
      icon: Icons.manage_search_rounded,
      message: context.ui('输入关键词，点击搜索或键盘上的搜索键'),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.ui('搜索'))),
    body: SafeArea(
      top: false,
      child: Column(
        children: [
          if (sourceUsesCatalogSearch(activeSource.value))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child:
                  usesMaterialYou
                      ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .secondaryContainer
                              .withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(
                            materialInnerRadius,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 18,
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.onSecondaryContainer,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.ui('此书源按目录逐页查找书名，可继续查找后续目录。'),
                                style: Theme.of(
                                  context,
                                ).textTheme.bodySmall?.copyWith(
                                  color:
                                      Theme.of(
                                        context,
                                      ).colorScheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                      : Text(context.ui('此书源按目录逐页查找书名，可继续查找后续目录。')),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: AppTextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText:
                    _searchType == 'author'
                        ? context.ui('输入作者名')
                        : context.ui('输入书名'),
                prefixIcon: AppIconButton(
                  tooltip: context.ui('搜索'),
                  icon: const Icon(Icons.search),
                  onPressed: _search,
                ),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (usesMaterialYou && _searchController.text.isNotEmpty)
                      AppIconButton(
                        tooltip: context.ui('清空'),
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          _resetQuery();
                        },
                      ),
                    AppIconButton(
                      tooltip: context.ui('执行搜索'),
                      icon: const Icon(Icons.arrow_forward_rounded),
                      onPressed: _search,
                    ),
                  ],
                ),
              ),
              onChanged: (_) => _resetQuery(),
              onSubmitted: (_) => _search(),
            ),
          ),
          if (MediaQuery.sizeOf(context).height -
                  MediaQuery.viewInsetsOf(context).bottom >
              280)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AppSegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: 'articlename',
                    label: Text(context.ui('书名')),
                  ),
                  ButtonSegment(
                    value: 'author',
                    label: Text(context.ui('作者')),
                    enabled: sourceSupportsAuthorSearch(activeSource.value),
                  ),
                ],
                selected: {_searchType},
                onSelectionChanged: (selection) {
                  _searchType = selection.first;
                  _resetQuery();
                },
              ),
            ),
          const SizedBox(height: 12),
          Expanded(child: _body()),
        ],
      ),
    ),
  );
}
