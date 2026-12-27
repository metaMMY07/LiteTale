use crate::downloading::RESTART_FLAG;
use crate::wenku8::{
    Bookcase, BookshelfItem, HomeBlock, NovelCover, NovelInfo, TagGroup, UserDetail, Volume,
};
use crate::Result;
use crate::CLIENT;
use crate::{
    database::entities::{
        active::{
            novel_download, novel_download_chapter, novel_download_volume,
            DOWNLOAD_STATUS_DELETING, DOWNLOAD_STATUS_FAILED, DOWNLOAD_STATUS_NOT_DOWNLOAD,
            DOWNLOAD_STATUS_SUCCESS,
        },
        CookieEntity, ReadingHistoryEntity, SignLogEntity,
    },
    downloading,
    wenku8::{BookcaseDto, Review},
};
use anyhow::Ok;
use serde::{Deserialize, Serialize};
use std::collections::HashSet;
use std::time::Duration;

#[flutter_rust_bridge::frb]
pub async fn wenku8_login(username: String, password: String, checkcode: String) -> Result<()> {
    CLIENT.login(&username, &password, &checkcode).await
}

#[flutter_rust_bridge::frb]
pub async fn wenku8_get_bookshelf() -> Result<Vec<BookshelfItem>> {
    CLIENT.get_bookshelf().await
}

pub async fn pre_login_state() -> Result<bool> {
    use reqwest::cookie::CookieStore;
    let url = reqwest::Url::parse(&format!("{}/", CLIENT.load_api_host().await))?;
    let store = crate::database::entities::cookie::cookie_store::DatabaseCookieStore {};
    Ok(store
        .cookies(&url)
        .and_then(|header| {
            header.to_str().ok().map(|cookies| {
                cookies.split(';').any(|cookie| {
                    cookie
                        .trim()
                        .split_once('=')
                        .is_some_and(|(name, value)| name == "jieqiUserInfo" && !value.is_empty())
                })
            })
        })
        .unwrap_or(false))
}

pub async fn logout() -> Result<()> {
    CookieEntity::delete_all().await?;
    Ok(())
}

/// 回傳 wenku8.net 的 session cookies 字串（格式：name=value; name2=value2）
/// 供 WebView 注入使用
pub async fn get_session_cookie_string() -> Result<String> {
    use reqwest::cookie::CookieStore;
    let url = reqwest::Url::parse(&format!("{}/", CLIENT.load_api_host().await))?;
    let store = crate::database::entities::cookie::cookie_store::DatabaseCookieStore {};
    Ok(store
        .cookies(&url)
        .and_then(|value| value.to_str().ok().map(str::to_owned))
        .unwrap_or_default())
}

pub async fn download_checkcode() -> Result<Vec<u8>> {
    CLIENT.checkcode().await
}

pub async fn user_detail() -> Result<UserDetail> {
    CLIENT.userdetail().await
}

pub async fn index() -> anyhow::Result<Vec<HomeBlock>> {
    let key = "INDEX_DATA".to_string();
    crate::cache_first(
        key,
        Duration::from_secs(60 * 10),
        Box::pin(async move { CLIENT.index().await }),
    )
    .await
}

pub async fn download_image(url: String) -> anyhow::Result<String> {
    crate::get_cached_image(url).await
}

pub async fn chapter_content(aid: String, cid: String) -> anyhow::Result<String> {
    let content = crate::get_chapter_content(&aid, &cid).await?;
    Ok(normalize_chapter_content(&content))
}

fn normalize_chapter_content(content: &str) -> String {
    content
        .lines()
        .filter(|line| !line.trim().is_empty())
        .map(|line| line.replace(|c: char| c.is_whitespace() && c != '\n', " "))
        .collect::<Vec<String>>()
        .join("\n")
}

pub async fn novel_info(aid: String) -> anyhow::Result<NovelInfo> {
    let key = format!("NOVEL_INFO${}", aid);
    crate::cache_first(
        key,
        Duration::from_secs(60 * 60),
        Box::pin(async move { CLIENT.novel_info(&aid).await }),
    )
    .await
}

pub async fn novel_reader(aid: String) -> anyhow::Result<Vec<Volume>> {
    let key = format!("NOVEL_READER${}", aid);
    crate::cache_first(
        key,
        Duration::from_secs(60 * 60),
        Box::pin(async move { CLIENT.novel_reader(&aid).await }),
    )
    .await
}

pub async fn update_history(
    novel_id: &str,
    novel_name: &str,
    volume_id: &str,
    volume_name: &str,
    chapter_id: &str,
    chapter_title: &str,
    progress: i32,
    progress_page: i32,
    cover: &str,
    author: &str,
) -> anyhow::Result<()> {
    ReadingHistoryEntity::upsert(
        novel_id,
        novel_name,
        volume_id,
        volume_name,
        chapter_id,
        chapter_title,
        progress,
        progress_page,
        cover,
        author,
    )
    .await?;
    ReadingHistoryEntity::delete_old_records().await?;
    Ok(())
}

pub async fn delete_all_history() -> anyhow::Result<()> {
    ReadingHistoryEntity::delete_all().await?;
    Ok(())
}

pub async fn delete_history_by_novel_id(novel_id: String) -> anyhow::Result<()> {
    ReadingHistoryEntity::delete_by_novel_id(novel_id.as_str()).await?;
    Ok(())
}

pub struct ReadingHistory {
    pub novel_id: String,
    pub novel_name: String,
    pub volume_id: String,
    pub volume_name: String,
    pub chapter_id: String,
    pub chapter_title: String,
    pub last_read_at: i64,
    pub progress: i32,      // 阅读进度 0-1
    pub progress_page: i32, // 阅读进度页码
    pub cover: String,
    pub author: String,
}

pub async fn novel_history_by_id(novel_id: &str) -> anyhow::Result<Option<ReadingHistory>> {
    Ok(ReadingHistoryEntity::find_latest_by_novel_id(novel_id)
        .await?
        .map(|history| ReadingHistory {
            novel_id: history.novel_id,
            novel_name: history.novel_name,
            volume_id: history.volume_id,
            volume_name: history.volume_name,
            chapter_id: history.chapter_id,
            chapter_title: history.chapter_title,
            last_read_at: history.last_read_at,
            progress: history.progress,
            progress_page: history.progress_page,
            cover: history.cover,
            author: history.author,
        }))
}

pub async fn list_reading_history(offset: i32, limit: i32) -> crate::Result<Vec<ReadingHistory>> {
    let histories = ReadingHistoryEntity::list_reading_history(offset, limit).await?;
    Ok(histories
        .into_iter()
        .map(|history| ReadingHistory {
            novel_id: history.novel_id,
            novel_name: history.novel_name,
            volume_id: history.volume_id,
            volume_name: history.volume_name,
            chapter_id: history.chapter_id,
            chapter_title: history.chapter_title,
            last_read_at: history.last_read_at,
            progress: history.progress,
            progress_page: history.progress_page,
            cover: history.cover,
            author: history.author,
        })
        .collect())
}

pub async fn tags() -> crate::Result<Vec<TagGroup>> {
    let key = "TAGS".to_string();
    crate::cache_first(
        key,
        Duration::from_secs(60 * 60),
        Box::pin(async move { CLIENT.tags().await }),
    )
    .await
}

#[derive(Debug, Serialize, Deserialize, Default)]
pub struct PageStatsNovelCover {
    pub current_page: i32,
    pub max_page: i32,
    pub records: Vec<NovelCover>,
}

pub async fn tag_page(
    tag: String,
    v: String,
    page_number: i32,
) -> anyhow::Result<PageStatsNovelCover> {
    let key = format!("TAG_PAGE${}${}${}", tag, v, page_number);
    let data = crate::cache_first(
        key,
        Duration::from_secs(60 * 60),
        Box::pin(async move { CLIENT.tag_page(&tag, &v, page_number).await }),
    )
    .await?;
    Ok(PageStatsNovelCover {
        current_page: data.current_page,
        max_page: data.max_page,
        records: data.records,
    })
}

pub async fn toplist(sort: String, page: i32) -> anyhow::Result<PageStatsNovelCover> {
    let key = format!("TOPLIST${}${}", sort, page);
    let data = crate::cache_first(
        key,
        Duration::from_secs(60 * 60),
        Box::pin(async move { CLIENT.toplist(&sort, page).await }),
    )
    .await?;
    Ok(PageStatsNovelCover {
        current_page: data.current_page,
        max_page: data.max_page,
        records: data.records,
    })
}

pub async fn articlelist(fullflag: i32, page: i32) -> anyhow::Result<PageStatsNovelCover> {
    let key = format!("ARTICLELIST${}${}", fullflag, page);
    let data = crate::cache_first(
        key,
        Duration::from_secs(60 * 60),
        Box::pin(async move { CLIENT.articlelist(fullflag, page).await }),
    )
    .await?;
    Ok(PageStatsNovelCover {
        current_page: data.current_page,
        max_page: data.max_page,
        records: data.records,
    })
}

pub async fn add_bookshelf(aid: String) -> anyhow::Result<()> {
    CLIENT.add_bookshelf(&aid).await
}

pub async fn delete_bookcase(bid: String) -> anyhow::Result<()> {
    CLIENT.delete_bookcase(&bid).await
}

pub async fn bookcase_list() -> anyhow::Result<Vec<Bookcase>> {
    CLIENT.bookcase_list().await
}

pub async fn book_in_case(case_id: String) -> anyhow::Result<BookcaseDto> {
    CLIENT.book_in_case(&case_id).await
}

pub async fn move_bookcase(
    bid_list: Vec<String>,
    from_bookcase_id: String,
    to_bookcase_id: String,
) -> anyhow::Result<()> {
    CLIENT
        .move_bookcase(bid_list, from_bookcase_id, to_bookcase_id)
        .await
}

#[derive(Debug, Serialize, Deserialize)]
pub struct SearchHistory {
    pub search_type: String,
    pub search_key: String,
    pub search_time: i64,
}

pub async fn search_histories() -> anyhow::Result<Vec<SearchHistory>> {
    let v = crate::database::entities::active::search_history::Entity::list_all().await?;
    Ok(v.into_iter()
        .map(|h| SearchHistory {
            search_type: h.search_type,
            search_key: h.search_key,
            search_time: h.search_time,
        })
        .collect())
}

pub async fn search(
    search_type: String,
    search_key: String,
    page: i32,
) -> anyhow::Result<PageStatsNovelCover> {
    crate::database::entities::active::search_history::Entity::save_or_update(
        search_type.clone(),
        search_key.clone(),
    )
    .await?;
    crate::database::entities::active::search_history::Entity::delete_old_records().await?;
    let key = format!("SEARCH_V2${}${}${}", search_type, search_key, page);
    let data = crate::cache_first(
        key,
        Duration::from_secs(60 * 60),
        Box::pin(async move {
            CLIENT
                .search_compatible(&search_type, &search_key, page)
                .await
        }),
    )
    .await?;
    Ok(PageStatsNovelCover {
        current_page: data.current_page,
        max_page: data.max_page,
        records: data.records,
    })
}

pub async fn auto_sign() -> anyhow::Result<bool> {
    if !SignLogEntity::is_signed_today().await? {
        CLIENT.sign().await?;
        SignLogEntity::sign().await?;
        SignLogEntity::delete_old_records().await?;
        Ok(true)
    } else {
        Ok(false)
    }
}

pub async fn download_novel(aid: String, cid_list: Vec<String>) -> anyhow::Result<()> {
    let novel_detail = novel_info(aid.clone()).await?;
    let volumes = novel_reader(aid.clone()).await?;
    let mut cid_list = cid_list;
    if cid_list.is_empty() {
        cid_list = volumes
            .iter()
            .flat_map(|v| v.chapters.iter().map(|c| c.cid.clone()))
            .collect();
    }
    let selected_cids: HashSet<&str> = cid_list.iter().map(String::as_str).collect();

    // 1. 先处理章节信息
    for volume in &volumes {
        let volume_id = volume.id.clone();
        for (chapter_idx, chapter) in volume.chapters.iter().enumerate() {
            let chapter_id = chapter.cid.clone();

            // 检查章节是否在下载列表中
            if selected_cids.contains(chapter_id.as_str()) {
                // 检查章节是否已存在
                if let Some(existing_chapter) =
                    novel_download_chapter::Entity::find_by_id(&chapter_id).await?
                {
                    if should_reset_existing_chapter_status(existing_chapter.download_status) {
                        novel_download_chapter::Entity::update_download_status(
                            &chapter_id,
                            DOWNLOAD_STATUS_NOT_DOWNLOAD,
                        )
                        .await?;
                    }
                    continue;
                }

                // 章节不存在，插入新章节
                let chapter_title = chapter.title.clone();
                let chapter_url = chapter.url.clone();

                novel_download_chapter::Entity::upsert(
                    &chapter_id,
                    &chapter_title,
                    &chapter_url,
                    &aid,
                    &volume_id,
                    DOWNLOAD_STATUS_NOT_DOWNLOAD,
                    0, // 总图片数初始为0
                    chapter_idx as i32,
                )
                .await?;
            }
        }
    }

    // 2. 处理卷信息
    for (volume_idx, volume) in volumes.iter().enumerate() {
        let volume_id = volume.id.clone();
        let volume_has_selected = volume
            .chapters
            .iter()
            .any(|c| selected_cids.contains(c.cid.as_str()));

        // 检查卷是否已存在
        if let Some(existing_volume) =
            novel_download_volume::Entity::find_by_id(&volume_id).await?
        {
            if should_reset_existing_volume_status(
                volume_has_selected,
                existing_volume.download_status,
            ) {
                novel_download_volume::Entity::update_download_status(
                    &volume_id,
                    DOWNLOAD_STATUS_NOT_DOWNLOAD,
                )
                .await?;
            }
        } else {
            // 卷不存在，插入新卷
            let volume_title = volume.title.clone();
            novel_download_volume::Entity::upsert(
                &volume_id,
                &aid,
                volume_idx as i32,
                &volume_title,
                DOWNLOAD_STATUS_NOT_DOWNLOAD,
            )
            .await?;
        }
    }

    // 3. 最后处理小说本体
    let novel_id = aid.clone();
    let all_chapters = novel_download_chapter::Entity::find_by_novel_id(&aid).await?;
    let chapter_statuses: Vec<i32> = all_chapters
        .iter()
        .map(|chapter| chapter.download_status)
        .collect();
    let (choose_chapter_count, download_chapter_count) =
        compute_download_chapter_counts(&chapter_statuses);
    let existing_novel = novel_download::Entity::find_by_novel_id(&novel_id).await?;
    let novel_name = novel_detail.title.clone();
    let cover_url = novel_detail.img_url.clone();
    let cover_status = preserved_cover_status(
        existing_novel
            .as_ref()
            .map(|novel| (novel.cover_download_status, novel.cover_url.as_str())),
        &cover_url,
        crate::DOWNLOAD_FOLDER
            .get()
            .map(|root| std::path::Path::new(root).join(&novel_id).join("cover")),
    )
    .await;
    let author = novel_detail.author.clone();
    let tags = novel_detail.tags.join(",");
    let introduce = novel_detail.introduce.clone();
    let trending = novel_detail.trending.clone();
    let is_animated = novel_detail.is_animated;
    let fin_update = novel_detail.fin_update.clone();
    let status = novel_detail.status.clone();

    novel_download::Entity::upsert(
        &novel_id,
        &novel_name,
        DOWNLOAD_STATUS_NOT_DOWNLOAD,
        &cover_url,
        cover_status,
        &author,
        &tags,
        choose_chapter_count,
        download_chapter_count,
        &introduce,
        &trending,
        is_animated,
        &fin_update,
        &status,
    )
    .await?;

    // 设置重启标志
    let mut restart_flag = RESTART_FLAG.lock().await;
    *restart_flag = true;

    Ok(())
}

pub async fn all_downloads() -> anyhow::Result<Vec<NovelDownload>> {
    let db = &*crate::database::ACTIVE_DB_CONNECT
        .get()
        .ok_or_else(|| anyhow::anyhow!("Active database is not initialized"))?
        .lock()
        .await;
    let downloads = novel_download::Entity::find_all_ordered_by_create_time(db).await?;

    Ok(downloads
        .into_iter()
        .map(|model| NovelDownload {
            novel_id: model.novel_id,
            novel_name: model.novel_name,
            download_status: model.download_status,
            cover_url: model.cover_url,
            cover_download_status: model.cover_download_status,
            author: model.author,
            tags: model.tags,
            choose_chapter_count: model.choose_chapter_count,
            download_chapter_count: model.download_chapter_count,
            create_time: model.create_time,
            download_time: model.download_time,
            introduce: model.introduce,
            trending: model.trending,
            is_animated: model.is_animated,
            fin_update: model.fin_update,
            status: model.status,
        })
        .collect())
}

pub async fn exists_download(novel_id: String) -> anyhow::Result<Option<ExistsDownload>> {
    // 1. 获取小说本体信息
    let novel = match novel_download::Entity::find_by_novel_id(&novel_id).await? {
        Some(novel) => novel,
        None => return Ok(None),
    };

    // 2. 获取卷信息
    let volumes = novel_download_volume::Entity::find_by_novel_id(&novel_id)
        .await?
        .into_iter()
        .map(|model| NovelDownloadVolume {
            id: model.id,
            novel_id: model.novel_id,
            volume_idx: model.volume_idx,
            title: model.title,
            download_status: model.download_status,
            create_time: model.create_time,
        })
        .collect();

    // 3. 获取章节信息
    let chapters = novel_download_chapter::Entity::find_by_novel_id(&novel_id)
        .await?
        .into_iter()
        .map(|model| NovelDownloadChapter {
            id: model.id,
            title: model.title,
            url: model.url,
            aid: model.aid,
            volume_id: model.volume_id,
            download_status: model.download_status,
            total_picture: model.total_picture,
            chapter_idx: model.chapter_idx,
        })
        .collect();

    // 4. 组装返回结果
    Ok(Some(ExistsDownload {
        novel_download: NovelDownload {
            novel_id: novel.novel_id,
            novel_name: novel.novel_name,
            download_status: novel.download_status,
            cover_url: novel.cover_url,
            cover_download_status: novel.cover_download_status,
            author: novel.author,
            tags: novel.tags,
            choose_chapter_count: novel.choose_chapter_count,
            download_chapter_count: novel.download_chapter_count,
            create_time: novel.create_time,
            download_time: novel.download_time,
            introduce: novel.introduce,
            trending: novel.trending,
            is_animated: novel.is_animated,
            fin_update: novel.fin_update,
            status: novel.status,
        },
        novel_download_volume: volumes,
        novel_download_chapter: chapters,
    }))
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct ExistsDownload {
    pub novel_download: NovelDownload,
    pub novel_download_volume: Vec<NovelDownloadVolume>,
    pub novel_download_chapter: Vec<NovelDownloadChapter>,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct NovelDownload {
    pub novel_id: String,
    pub novel_name: String,
    pub download_status: i32,
    pub cover_url: String,
    pub cover_download_status: i32,
    pub author: String,
    pub tags: String,
    pub choose_chapter_count: i32,
    pub download_chapter_count: i32,
    pub create_time: i64,
    pub download_time: i64,
    pub introduce: String,
    pub trending: String,
    pub is_animated: bool,
    pub fin_update: String,
    pub status: String,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct NovelDownloadVolume {
    pub id: String,
    pub novel_id: String,
    pub volume_idx: i32,
    pub title: String,
    pub download_status: i32,
    pub create_time: i64,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct NovelDownloadChapter {
    pub id: String,
    pub title: String,
    pub url: String,
    pub aid: String,
    pub volume_id: String,
    pub download_status: i32,
    pub total_picture: i32,
    pub chapter_idx: i32,
}

pub async fn get_api_host() -> anyhow::Result<String> {
    Ok(CLIENT.load_api_host().await)
}

pub async fn set_api_host(api_host: String) -> anyhow::Result<()> {
    crate::set_api_host(api_host).await
}

pub async fn delete_download(novel_id: String) -> anyhow::Result<()> {
    // 设置小说下载状态为删除中
    novel_download::Entity::update_status(&novel_id, DOWNLOAD_STATUS_DELETING).await?;

    // 设置重启标志
    let mut restart_flag = RESTART_FLAG.lock().await;
    *restart_flag = true;

    Ok(())
}

pub async fn clean_all_web_cache() -> anyhow::Result<()> {
    crate::cache_manager::clean_all_web_cache().await?;
    Ok(())
}

pub async fn reset_fail_downloads() -> Result<()> {
    downloading::reset_fail_downloads().await?;
    Ok(())
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct PageStatsReviews {
    pub current_page: i32,
    pub max_page: i32,
    pub records: Vec<Review>,
}

pub async fn reviews(aid: String, page_number: i32) -> Result<PageStatsReviews> {
    let key = format!("reviews${}${}", aid, page_number);
    let data = crate::cache_first(
        key,
        Duration::from_secs(60 * 60),
        Box::pin(async move { CLIENT.reviews(aid.as_str(), page_number).await }),
    )
    .await?;
    Ok(PageStatsReviews {
        current_page: data.current_page,
        max_page: data.max_page,
        records: data.records,
    })
}

fn compute_download_chapter_counts(statuses: &[i32]) -> (i32, i32) {
    let total = i32::try_from(statuses.len()).unwrap_or(i32::MAX);
    let success = i32::try_from(
        statuses
            .iter()
            .filter(|&&status| status == DOWNLOAD_STATUS_SUCCESS)
            .count(),
    )
    .unwrap_or(i32::MAX);
    (total, success)
}

fn should_reset_existing_chapter_status(status: i32) -> bool {
    status == DOWNLOAD_STATUS_FAILED
}

fn should_reset_existing_volume_status(
    volume_has_selected_chapter: bool,
    existing_status: i32,
) -> bool {
    volume_has_selected_chapter || existing_status == DOWNLOAD_STATUS_FAILED
}

async fn preserved_cover_status(
    existing: Option<(i32, &str)>,
    cover_url: &str,
    path: Option<std::path::PathBuf>,
) -> i32 {
    if let (Some((DOWNLOAD_STATUS_SUCCESS, old_url)), Some(path)) = (existing, path) {
        if old_url == cover_url && crate::cache_manager::is_usable_image(path).await {
            return DOWNLOAD_STATUS_SUCCESS;
        }
    }
    DOWNLOAD_STATUS_NOT_DOWNLOAD
}

#[cfg(test)]
mod tests {
    use super::{
        compute_download_chapter_counts, normalize_chapter_content, preserved_cover_status,
        should_reset_existing_chapter_status, should_reset_existing_volume_status,
        DOWNLOAD_STATUS_FAILED, DOWNLOAD_STATUS_NOT_DOWNLOAD, DOWNLOAD_STATUS_SUCCESS,
    };

    #[test]
    fn compute_download_chapter_counts_tracks_total_and_succeeded() {
        assert_eq!(compute_download_chapter_counts(&[]), (0, 0));
        assert_eq!(
            compute_download_chapter_counts(&[
                DOWNLOAD_STATUS_SUCCESS,
                DOWNLOAD_STATUS_NOT_DOWNLOAD,
                DOWNLOAD_STATUS_FAILED,
                DOWNLOAD_STATUS_SUCCESS,
            ]),
            (4, 2)
        );
    }

    #[test]
    fn should_reset_only_failed_chapters_for_retry() {
        assert!(should_reset_existing_chapter_status(DOWNLOAD_STATUS_FAILED));
        assert!(!should_reset_existing_chapter_status(
            DOWNLOAD_STATUS_NOT_DOWNLOAD
        ));
        assert!(!should_reset_existing_chapter_status(
            DOWNLOAD_STATUS_SUCCESS
        ));
    }

    #[tokio::test]
    async fn preserved_cover_status_requires_same_url_and_usable_file() {
        let path = std::env::temp_dir().join(format!("litetale-cover-{}", std::process::id()));
        image::RgbImage::new(1, 1)
            .save_with_format(&path, image::ImageFormat::Png)
            .unwrap();
        let url = "https://example.org/a.png";
        let saved = Some((DOWNLOAD_STATUS_SUCCESS, url));
        assert_eq!(
            preserved_cover_status(saved, url, Some(path.clone())).await,
            DOWNLOAD_STATUS_SUCCESS
        );
        assert_eq!(
            preserved_cover_status(saved, "https://example.org/b.png", Some(path.clone())).await,
            DOWNLOAD_STATUS_NOT_DOWNLOAD
        );
        for previous in [
            None,
            Some((DOWNLOAD_STATUS_FAILED, url)),
            Some((DOWNLOAD_STATUS_NOT_DOWNLOAD, url)),
        ] {
            assert_eq!(
                preserved_cover_status(previous, url, Some(path.clone())).await,
                DOWNLOAD_STATUS_NOT_DOWNLOAD
            );
        }
        std::fs::write(&path, b"broken").unwrap();
        assert_eq!(
            preserved_cover_status(saved, url, Some(path.clone())).await,
            DOWNLOAD_STATUS_NOT_DOWNLOAD
        );
        std::fs::remove_file(&path).unwrap();
        assert_eq!(
            preserved_cover_status(saved, url, Some(path)).await,
            DOWNLOAD_STATUS_NOT_DOWNLOAD
        );
    }

    #[test]
    fn normalize_chapter_content_strips_blank_lines_and_normalizes_inline_ws() {
        let input = "第一行\t制表符\r\n   \r\n\n第二行\u{3000}空格\n\n\n第三行";
        assert_eq!(
            normalize_chapter_content(input),
            "第一行 制表符\n第二行 空格\n第三行"
        );
    }

    #[test]
    fn should_reset_existing_volume_status_preserves_unselected_completed_volumes() {
        assert!(!should_reset_existing_volume_status(
            false,
            DOWNLOAD_STATUS_SUCCESS
        ));
        assert!(should_reset_existing_volume_status(
            true,
            DOWNLOAD_STATUS_SUCCESS
        ));
        assert!(should_reset_existing_volume_status(
            false,
            DOWNLOAD_STATUS_FAILED
        ));
    }
}
