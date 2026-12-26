import 'package:flutter/material.dart';
import 'package:wild/l10n/app_strings.dart';
import 'package:wild/widgets/book_grid_delegate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/src/rust/wenku8/models.dart' as w8;
import 'package:wild/widgets/novel_card.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/widgets/app_loading_indicator.dart';

import '../home/recommend_cubit.dart';

class RecommendPage extends StatelessWidget {
  const RecommendPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<RecommendCubit, RecommendState>(
      builder: (context, state) {
        if (state is RecommendLoading) {
          return const CenteredLoadingIndicator();
        }

        if (state is RecommendError) {
          return RefreshIndicator.adaptive(
            onRefresh: () => context.read<RecommendCubit>().load(),
            child: ListView(
              children: [
                SizedBox(
                  height: MediaQuery.of(context).size.height - 100,
                  child: Center(
                    child: Text(
                      context.uiFormat('加载失败 (下拉刷新): {0}', [state.message]),
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        if (state is RecommendLoaded) {
          return RefreshIndicator.adaptive(
            onRefresh: () => context.read<RecommendCubit>().load(),
            child: ListView.builder(
              itemCount: state.blocks.length,
              itemBuilder: (context, index) {
                final block = state.blocks[index];
                return _HomeBlockWidget(block: block);
              },
            ),
          );
        }

        return const SizedBox.shrink();
      },
    );
  }
}

class _HomeBlockWidget extends StatelessWidget {
  final w8.HomeBlock block;

  const _HomeBlockWidget({required this.block});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            block.title,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: BookGridDelegate(
              sectionItemCount: block.list.length,
              childAspectRatio: 207 / 307,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: block.list.length,
            itemBuilder: (context, index) {
              final novel = block.list[index];
              return NovelCard.fromNovelCover(
                novel: novel,
                source: sourceOf(novel.aid),
                onTap: () {
                  Navigator.pushNamed(
                    context,
                    '/novel/info',
                    arguments: novel.aid,
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
