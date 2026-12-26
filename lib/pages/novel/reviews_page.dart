import 'dart:async';
import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:wild/models/source_comment.dart';
import 'package:wild/services/read_request.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart' as api;
import 'package:wild/settings/settings_widgets.dart' show settingsAppBar;
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart' show usesAppleGlass;
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/bili_recovery_button.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/source_website.dart';
import 'package:wild/widgets/wenku8_recovery_button.dart';

typedef ReviewsLoader =
    Future<SourceCommentPage> Function(
      String bookId, {
      int page,
      CommentFeed feed,
      String? threadId,
      bool refresh,
    });

class ReviewsPage extends StatefulWidget {
  const ReviewsPage({
    super.key,
    required this.aid,
    required this.title,
    this.loader = api.loadBookComments,
    this.feeds,
    this.threadId,
    this.parentComment,
  });
  final String aid, title;
  final ReviewsLoader loader;
  final List<CommentFeed>? feeds;
  final String? threadId;
  final SourceComment? parentComment;

  @override
  State<ReviewsPage> createState() => _ReviewsPageState();
}

class _ReviewsPageState extends State<ReviewsPage> {
  final _scroll = ScrollController();
  List<SourceComment> _items = const [];
  CommentFeed _feed = CommentFeed.comments;
  int _page = 0, _serial = 0;
  bool _loading = false, _hasMore = false, _loaded = false;
  bool _retryRefresh = false;
  String? _notice;
  Object? _error;
  ReadRequest? _request;

  List<CommentFeed> get _feeds =>
      widget.threadId == null
          ? widget.feeds ?? api.sourceCommentFeeds(widget.aid)
          : const [CommentFeed.comments];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    unawaited(_load());
  }

  @override
  void didUpdateWidget(ReviewsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.aid != widget.aid || oldWidget.threadId != widget.threadId) {
      _reset();
      unawaited(_load());
    }
  }

  void _reset() {
    _request?.cancel();
    _serial++;
    _items = const [];
    _page = 0;
    _loading = false;
    _hasMore = false;
    _loaded = false;
    _notice = null;
    _error = null;
    _retryRefresh = false;
    _feed = CommentFeed.comments;
  }

  void _onScroll() {
    if (_scroll.hasClients &&
        _scroll.position.extentAfter < 240 &&
        _loaded &&
        _hasMore &&
        !_loading &&
        _error == null) {
      unawaited(_load());
    }
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading && !refresh) return;
    _request?.cancel();
    final request = _request = ReadRequest();
    final serial = ++_serial;
    final book = widget.aid;
    final session = api.readerSessionGeneration(book);
    final next = refresh || !_loaded ? 1 : _page + 1;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ReadRequest.run(
        request,
        () => request.wait(
          widget.loader(
            book,
            page: next,
            feed: _feed,
            threadId: widget.threadId,
            refresh: refresh,
          ),
        ),
      );
      if (!mounted || serial != _serial || request.isCancelled) return;
      if (session != api.readerSessionGeneration(book)) {
        throw const SourceCommentException('书源或账号已变化，请刷新评论');
      }
      if (result.page != next) {
        throw const SourceCommentException('原站返回的评论页码不匹配');
      }
      final existing = next == 1 ? <SourceComment>[] : _items;
      final seen = existing.map((c) => c.id).toSet();
      final added = result.items.where((c) => seen.add(c.id)).toList();
      if (next > 1 && result.hasMore && added.isEmpty) {
        throw const SourceCommentException('原站返回了重复评论，请稍后重试');
      }
      final combined = [...existing, ...added];
      if (combined.length > 2000 ||
          combined.fold<int>(0, (n, c) => n + c.weight) > 4 * 1024 * 1024) {
        throw const SourceCommentException('本次已加载较多评论，请刷新后查看最新评论');
      }
      setState(() {
        _items = combined;
        _page = result.page;
        _hasMore = result.hasMore;
        _notice = result.notice;
        _loaded = true;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || serial != _serial || request.isCancelled) return;
      setState(() {
        _loading = false;
        _error = error;
        _retryRefresh = refresh;
        if (session != api.readerSessionGeneration(book)) {
          _items = const [];
          _page = 0;
          _hasMore = false;
          _loaded = false;
        }
      });
    }
  }

  Future<void> _refresh() => _load(refresh: true);

  void _changeFeed(Set<CommentFeed> selected) {
    final next = selected.single;
    if (next == _feed) return;
    setState(() {
      _reset();
      _feed = next;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    unawaited(_load());
  }

  @override
  void dispose() {
    _serial++;
    _request?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Widget _errorView() {
    final source = sourceOf(widget.aid);
    final recovery =
        Wenku8RecoveryButton.canRecover(
              source: source,
              error: _error,
              allowManualVerification: true,
            )
            ? Wenku8RecoveryButton(
              error: _error,
              source: source,
              onRecovered: _refresh,
              allowManualVerification: true,
              label: context.ui('站点验证'),
              filled: true,
            )
            : source == SourceId.bili || source == SourceId.huanmeng
            ? BiliRecoveryButton(
              error: _error,
              source: source,
              onRecovered: _refresh,
            )
            : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          const Icon(Icons.chat_bubble_outline, size: 32),
          const SizedBox(height: 12),
          Text(
            context.ui('评论加载失败'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text('$_error', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          SourceErrorActionRow(
            action: recovery,
            reload: SourceReloadIconButton(
              onPressed:
                  _loading
                      ? null
                      : () => _load(refresh: _retryRefresh || !_loaded),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final source = sourceOf(widget.aid);
    final apple = usesAppleGlass;
    final pageTitle =
        widget.threadId != null
            ? context.ui('评论回复')
            : apple && _feed == CommentFeed.reviews
            ? context.ui('书评')
            : context.ui('评论');
    return Scaffold(
      appBar:
          apple
              ? settingsAppBar(context, pageTitle)
              : AppBar(title: Text(pageTitle)),
      body:
          !_loaded && _loading
              ? SourceLoadingIndicator(source: source, requestKey: _request)
              : RefreshIndicator.adaptive(
                onRefresh: _refresh,
                child: ListView(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    16,
                    apple ? 8 : 12,
                    16,
                    24 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    if (!apple) ...[
                      Text(widget.title, style: theme.textTheme.titleLarge),
                      const SizedBox(height: 4),
                      Text(
                        context.uiFormat('{0} · 原站评论', [source.label]),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    if (_feeds.length > 1) ...[
                      SizedBox(height: apple ? 8 : 16),
                      AppSegmentedButton<CommentFeed>(
                        segments: [
                          ButtonSegment(
                            value: CommentFeed.comments,
                            label: Text(context.ui('简评')),
                          ),
                          ButtonSegment(
                            value: CommentFeed.reviews,
                            label: Text(context.ui('书评')),
                          ),
                        ],
                        selected: {_feed},
                        onSelectionChanged: _changeFeed,
                      ),
                    ],
                    if (_notice != null && _notice!.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(_notice!, style: theme.textTheme.bodyMedium),
                    ],
                    if (widget.parentComment case final parent?)
                      _CommentTile(comment: parent, apple: apple),
                    SizedBox(height: apple ? 4 : 12),
                    if (_loaded &&
                        _items.isEmpty &&
                        _notice == null &&
                        _error == null)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: AppEmptyState(
                          icon: Icons.chat_bubble_outline_rounded,
                          message: context.ui('暂无评论'),
                        ),
                      ),
                    for (final comment in _items)
                      _CommentTile(
                        key: ValueKey(
                          '${widget.aid}:${_feed.name}:${comment.id}',
                        ),
                        comment: comment,
                        apple: apple,
                        onReplies:
                            !comment.canOpenThread
                                ? null
                                : () => Navigator.of(context).push(
                                  HorizontalCoverPageRoute(
                                    builder:
                                        (_) => ReviewsPage(
                                          aid: widget.aid,
                                          title: widget.title,
                                          threadId: comment.id,
                                          parentComment: comment,
                                          loader: widget.loader,
                                        ),
                                  ),
                                ),
                      ),
                    if (_error != null) _errorView(),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: AppLoadingIndicator()),
                      )
                    else if (_hasMore && _error == null)
                      apple
                          ? Padding(
                            padding: const EdgeInsets.only(top: 8, bottom: 8),
                            child: Center(
                              child: CupertinoButton(
                                padding: EdgeInsets.zero,
                                minSize: 44,
                                onPressed: _load,
                                child: Text(
                                  context.ui('加载更多评论'),
                                  style: TextStyle(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          )
                          : AppButton.text(
                            onPressed: _load,
                            child: Text(context.ui('加载更多评论')),
                          ),
                  ],
                ),
              ),
    );
  }
}

/// 44pt round initial avatar shared by the iOS and Android comment layouts.
/// The fill follows the live theme primary; the initial always stays white.
class _CommentAvatar extends StatelessWidget {
  const _CommentAvatar({required this.commentId, required this.author});

  final String commentId;
  final String author;

  @override
  Widget build(BuildContext context) {
    final name = author.trim();
    final initial = name.characters.isEmpty ? '匿' : name.characters.first;
    final fill = Theme.of(context).colorScheme.primary;
    return ExcludeSemantics(
      child: Container(
        key: ValueKey('comment-avatar-$commentId'),
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            initial,
            maxLines: 1,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              height: 1.1,
            ),
          ),
        ),
      ),
    );
  }
}

class _CommentTile extends StatefulWidget {
  const _CommentTile({
    super.key,
    required this.comment,
    this.onReplies,
    this.apple = false,
  });
  final SourceComment comment;
  final VoidCallback? onReplies;
  final bool apple;
  @override
  State<_CommentTile> createState() => _CommentTileState();
}

class _CommentTileState extends State<_CommentTile> {
  bool _revealed = false, _expanded = false, _replies = false;
  @override
  void didUpdateWidget(_CommentTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.comment != widget.comment) {
      _revealed = false;
      _expanded = false;
      _replies = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.apple) return _buildIos(context);
    final comment = widget.comment;
    final theme = Theme.of(context);
    return IosSolidCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CommentAvatar(commentId: comment.id, author: comment.author),
            const SizedBox(width: 12),
            Expanded(
              key: ValueKey('comment-body-${comment.id}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    comment.author.isEmpty
                        ? context.ui('匿名读者')
                        : comment.author,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (comment.time.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(comment.time, style: theme.textTheme.bodySmall),
                  ],
                  const SizedBox(height: 12),
                  if (comment.spoiler && !_revealed)
                    AppButton.tonal(
                      onPressed: () => setState(() => _revealed = true),
                      child: Text(context.ui('含剧透，点击查看')),
                    )
                  else ...[
                    if (comment.title.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          comment.title,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    SelectableText(
                      comment.content,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.55),
                      maxLines:
                          !_expanded && comment.content.length > 450 ? 8 : null,
                    ),
                    if (comment.content.length > 450)
                      AppButton.text(
                        onPressed: () => setState(() => _expanded = !_expanded),
                        child: Text(
                          _expanded ? context.ui('收起') : context.ui('展开全文'),
                        ),
                      ),
                    if (comment.preview)
                      Text(
                        context.ui('原站公开摘要'),
                        style: theme.textTheme.bodySmall,
                      ),
                    if (comment.replies.isNotEmpty)
                      AppButton.text(
                        onPressed: () => setState(() => _replies = !_replies),
                        child: Text(
                          _replies
                              ? '收起回复 / 引用'
                              : '查看回复 / 引用（${comment.replies.length}）',
                        ),
                      ),
                    if (_replies)
                      for (final reply in comment.replies)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(top: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color:
                                usesMaterialYou
                                    ? theme.colorScheme.surfaceContainerHighest
                                        .withValues(alpha: 0.55)
                                    : theme.colorScheme.onSurface.withValues(
                                      alpha: 0.05,
                                    ),
                            borderRadius: BorderRadius.circular(
                              usesMaterialYou ? materialInnerRadius : 12,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${reply.title.isEmpty ? '' : '${reply.title} · '}${reply.author}',
                                style: theme.textTheme.labelLarge,
                              ),
                              if (reply.time.isNotEmpty)
                                Text(
                                  reply.time,
                                  style: theme.textTheme.bodySmall,
                                ),
                              const SizedBox(height: 6),
                              SelectableText(
                                reply.content,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                    if (widget.onReplies != null)
                      AppButton.text(
                        onPressed: widget.onReplies,
                        child: Text(
                          context.uiFormat('查看回复（{0}）', [comment.replyCount]),
                        ),
                      )
                    else if (comment.replyCount > 0 && comment.replies.isEmpty)
                      Text(
                        context.uiFormat('{0} 条原站回复', [comment.replyCount]),
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIos(BuildContext context) {
    final comment = widget.comment;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final author =
        comment.author.trim().isEmpty ? '匿名读者' : comment.author.trim();
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final contentStyle = theme.textTheme.bodyLarge?.copyWith(
      height: 1.55,
      color: colors.onSurface,
    );

    Widget textAction(
      String label,
      VoidCallback? onPressed, {
      IconData? icon,
    }) => CupertinoButton(
      padding: EdgeInsets.zero,
      minSize: 32,
      pressedOpacity: .65,
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: colors.primary),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              color: colors.primary,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );

    Widget reply(String author, String time, String content) => Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsetsDirectional.only(start: 12),
      decoration: BoxDecoration(
        border: BorderDirectional(
          start: BorderSide(
            color: colors.outlineVariant.withValues(alpha: .55),
            width: 2,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            author.isEmpty ? context.ui('匿名读者') : author,
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (time.isNotEmpty)
            Text(
              time,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: 4),
          SelectableText(
            content,
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.5,
              color: colors.onSurface,
            ),
          ),
        ],
      ),
    );

    return Padding(
      key: ValueKey('ios-comment-${comment.id}'),
      padding: const EdgeInsets.only(top: 14, bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CommentAvatar(commentId: comment.id, author: comment.author),
          const SizedBox(width: 12),
          Expanded(
            key: ValueKey('comment-body-${comment.id}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (comment.time.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(comment.time, style: muted),
                ],
                const SizedBox(height: 8),
                if (comment.spoiler && !_revealed)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: CupertinoButton(
                      padding: EdgeInsets.zero,
                      minSize: 32,
                      onPressed: () => setState(() => _revealed = true),
                      child: Text(
                        context.ui('含剧透，点击查看'),
                        style: TextStyle(color: colors.primary),
                      ),
                    ),
                  )
                else ...[
                  if (comment.title.isNotEmpty) ...[
                    Text(
                      comment.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  SelectableText(
                    comment.content,
                    style: contentStyle,
                    maxLines:
                        !_expanded && comment.content.length > 450 ? 8 : null,
                  ),
                  if (comment.content.length > 450)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: textAction(_expanded ? '收起' : '展开全文', () {
                        setState(() => _expanded = !_expanded);
                      }),
                    ),
                  if (comment.preview)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(context.ui('原站公开摘要'), style: muted),
                    ),
                  if (comment.replies.isNotEmpty)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: textAction(
                        _replies ? '收起回复' : '查看回复（${comment.replies.length}）',
                        () => setState(() => _replies = !_replies),
                      ),
                    ),
                  if (_replies)
                    for (final replyComment in comment.replies)
                      reply(
                        replyComment.author,
                        replyComment.time,
                        replyComment.content,
                      ),
                  if (widget.onReplies != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: textAction(
                        comment.replyCount > 0
                            ? '回复 ${comment.replyCount}'
                            : '回复',
                        widget.onReplies,
                        icon: CupertinoIcons.reply,
                      ),
                    )
                  else if (comment.replyCount > 0 && comment.replies.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        context.uiFormat('{0} 条原站回复', [comment.replyCount]),
                        style: muted,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
