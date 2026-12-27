use sea_orm::{prelude::*, Order, QueryOrder, QuerySelect, Set};
use serde::{Deserialize, Serialize};
use std::ops::Deref;

#[derive(Clone, Debug, PartialEq, Eq, DeriveEntityModel, Serialize, Deserialize)]
#[sea_orm(table_name = "reading_history")]
pub struct Model {
    #[sea_orm(primary_key, auto_increment = false)]
    pub novel_id: String,
    pub novel_name: String,
    pub volume_id: String,
    pub volume_name: String,
    pub chapter_id: String,
    pub chapter_title: String,
    pub last_read_at: i64,
    pub progress: i32,
    pub progress_page: i32,
    pub cover: String,
    pub author: String,
}

#[derive(Copy, Clone, Debug, EnumIter, DeriveRelation)]
pub enum Relation {}

impl ActiveModelBehavior for ActiveModel {}

pub(super) mod migrations {

    pub(crate) mod m000001_create_table_reading_histories {
        use sea_orm::{ConnectionTrait, Schema};
        use sea_orm_migration::{MigrationName, MigrationTrait, SchemaManager};

        pub struct Migration;

        impl MigrationName for Migration {
            fn name(&self) -> &str {
                "m000001_create_table_reading_histories"
            }
        }

        #[async_trait::async_trait]
        impl MigrationTrait for Migration {
            async fn up(
                &self,
                manager: &SchemaManager,
            ) -> std::result::Result<(), sea_orm_migration::DbErr> {
                let db = manager.get_connection();
                let backend = db.get_database_backend();
                let schema = Schema::new(backend);
                manager
                    .create_table(
                        schema
                            .create_table_from_entity(super::super::Entity)
                            .if_not_exists()
                            .to_owned(),
                    )
                    .await?;
                Ok(())
            }

            async fn down(
                &self,
                _manager: &SchemaManager,
            ) -> std::result::Result<(), sea_orm_migration::DbErr> {
                Ok(())
            }
        }
    }

    pub(crate) mod m000002_idx_reading_histories_novel_id {
        use sea_orm::sea_query::Index;
        use sea_orm::EntityName;
        use sea_orm_migration::{MigrationName, MigrationTrait, SchemaManager};

        pub struct Migration;

        impl MigrationName for Migration {
            fn name(&self) -> &str {
                "m000002_idx_reading_histories_novel_id"
            }
        }

        #[async_trait::async_trait]
        impl MigrationTrait for Migration {
            async fn up(
                &self,
                manager: &SchemaManager,
            ) -> std::result::Result<(), sea_orm_migration::DbErr> {
                manager
                    .create_index(
                        Index::create()
                            .if_not_exists()
                            .name("idx_reading_histories_novel_id")
                            .table(super::super::Entity.table_ref())
                            .col(super::super::Column::NovelId)
                            .to_owned(),
                    )
                    .await?;
                Ok(())
            }

            async fn down(
                &self,
                _manager: &SchemaManager,
            ) -> std::result::Result<(), sea_orm_migration::DbErr> {
                Ok(())
            }
        }
    }

    pub(crate) mod m000003_create_table_reading_histories_volume {
        use sea_orm::sea_query::Table;
        use sea_orm::{ConnectionTrait, EntityName, IdenStatic, Schema};
        use sea_orm_migration::{MigrationName, MigrationTrait, SchemaManager};

        pub struct Migration;

        impl MigrationName for Migration {
            fn name(&self) -> &str {
                "m000003_create_table_reading_histories_volume"
            }
        }

        #[async_trait::async_trait]
        impl MigrationTrait for Migration {
            async fn up(
                &self,
                manager: &SchemaManager,
            ) -> std::result::Result<(), sea_orm_migration::DbErr> {
                let db = manager.get_connection();
                let backend = db.get_database_backend();
                let schema = Schema::new(backend);
                if !manager
                    .has_column(
                        super::super::Entity.table_name(),
                        super::super::Column::VolumeId.as_str(),
                    )
                    .await?
                {
                    manager
                        .alter_table(
                            Table::alter()
                                .table(super::super::Entity.table_ref())
                                .add_column(schema.get_column_def::<super::super::Entity>(
                                    super::super::Column::VolumeId,
                                ))
                                .to_owned(),
                        )
                        .await?;
                }
                if !manager
                    .has_column(
                        super::super::Entity.table_name(),
                        super::super::Column::NovelId.as_str(),
                    )
                    .await?
                {
                    manager
                        .alter_table(
                            Table::alter()
                                .table(super::super::Entity.table_ref())
                                .add_column(schema.get_column_def::<super::super::Entity>(
                                    super::super::Column::NovelId,
                                ))
                                .to_owned(),
                        )
                        .await?;
                }
                Ok(())
            }

            async fn down(
                &self,
                _manager: &SchemaManager,
            ) -> std::result::Result<(), sea_orm_migration::DbErr> {
                Ok(())
            }
        }
    }

    pub(crate) mod m000003_create_table_reading_histories_cover_author {
        use sea_orm::sea_query::Table;
        use sea_orm::{ConnectionTrait, EntityName, IdenStatic, Schema};
        use sea_orm_migration::{MigrationName, MigrationTrait, SchemaManager};

        pub struct Migration;

        impl MigrationName for Migration {
            fn name(&self) -> &str {
                "m000003_create_table_reading_histories_cover_author"
            }
        }

        #[async_trait::async_trait]
        impl MigrationTrait for Migration {
            async fn up(
                &self,
                manager: &SchemaManager,
            ) -> std::result::Result<(), sea_orm_migration::DbErr> {
                let db = manager.get_connection();
                let backend = db.get_database_backend();
                let schema = Schema::new(backend);
                if !manager
                    .has_column(
                        super::super::Entity.table_name(),
                        super::super::Column::Cover.as_str(),
                    )
                    .await?
                {
                    manager
                        .alter_table(
                            Table::alter()
                                .table(super::super::Entity.table_ref())
                                .add_column(schema.get_column_def::<super::super::Entity>(
                                    super::super::Column::Cover,
                                ))
                                .to_owned(),
                        )
                        .await?;
                }
                if !manager
                    .has_column(
                        super::super::Entity.table_name(),
                        super::super::Column::Author.as_str(),
                    )
                    .await?
                {
                    manager
                        .alter_table(
                            Table::alter()
                                .table(super::super::Entity.table_ref())
                                .add_column(schema.get_column_def::<super::super::Entity>(
                                    super::super::Column::Author,
                                ))
                                .to_owned(),
                        )
                        .await?;
                }
                Ok(())
            }

            async fn down(
                &self,
                _manager: &SchemaManager,
            ) -> std::result::Result<(), sea_orm_migration::DbErr> {
                Ok(())
            }
        }
    }

    pub(crate) mod m000004_add_progress_page {
        use sea_orm::sea_query::Table;
        use sea_orm::{ConnectionTrait, EntityName, IdenStatic, Schema};
        use sea_orm_migration::{MigrationName, MigrationTrait, SchemaManager};

        pub struct Migration;

        impl MigrationName for Migration {
            fn name(&self) -> &str {
                "m000004_add_progress_page"
            }
        }

        #[async_trait::async_trait]
        impl MigrationTrait for Migration {
            async fn up(
                &self,
                manager: &SchemaManager,
            ) -> std::result::Result<(), sea_orm_migration::DbErr> {
                let db = manager.get_connection();
                let backend = db.get_database_backend();
                let schema = Schema::new(backend);
                if !manager
                    .has_column(
                        super::super::Entity.table_name(),
                        super::super::Column::ProgressPage.as_str(),
                    )
                    .await?
                {
                    manager
                        .alter_table(
                            Table::alter()
                                .table(super::super::Entity.table_ref())
                                .add_column(
                                    schema
                                        .get_column_def::<super::super::Entity>(
                                            super::super::Column::ProgressPage,
                                        )
                                        .default(sea_orm::Value::Int(Some(0))),
                                )
                                .to_owned(),
                        )
                        .await?;
                }
                Ok(())
            }

            async fn down(
                &self,
                _manager: &SchemaManager,
            ) -> std::result::Result<(), sea_orm_migration::DbErr> {
                Ok(())
            }
        }
    }
}

impl Entity {
    pub async fn list_reading_history(offset: i32, limit: i32) -> crate::Result<Vec<Model>> {
        let Some((safe_offset, safe_limit)) = sanitize_page_bounds(offset, limit) else {
            return Ok(Vec::new());
        };
        let db = super::get_connect().await;
        let records = Entity::find()
            .order_by(Column::LastReadAt, Order::Desc)
            .offset(safe_offset)
            .limit(safe_limit)
            .all(&*db)
            .await?;
        Ok(records)
    }

    /// 获取指定小说最新的阅读记录
    pub async fn find_latest_by_novel_id(novel_id: &str) -> crate::Result<Option<Model>> {
        let db = super::get_connect().await;
        let record = Entity::find()
            .filter(Column::NovelId.eq(novel_id))
            .order_by(Column::LastReadAt, Order::Desc)
            .one(&*db)
            .await?;
        Ok(record)
    }

    pub(crate) async fn upsert_in_db(
        db: &impl ConnectionTrait,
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
        last_read_at: i64,
    ) -> crate::Result<()> {
        let model = ActiveModel {
            novel_id: Set(novel_id.to_string()),
            novel_name: Set(novel_name.to_string()),
            volume_id: Set(volume_id.to_string()),
            volume_name: Set(volume_name.to_string()),
            chapter_id: Set(chapter_id.to_string()),
            chapter_title: Set(chapter_title.to_string()),
            last_read_at: Set(last_read_at),
            progress: Set(progress),
            progress_page: Set(progress_page),
            cover: Set(cover.to_string()),
            author: Set(author.to_string()),
        };
        Entity::insert(model)
            .on_conflict(
                sea_orm::sea_query::OnConflict::column(Column::NovelId)
                    .update_columns([
                        Column::NovelName,
                        Column::VolumeId,
                        Column::VolumeName,
                        Column::ChapterId,
                        Column::ChapterTitle,
                        Column::LastReadAt,
                        Column::Progress,
                        Column::ProgressPage,
                        Column::Cover,
                        Column::Author,
                    ])
                    .to_owned(),
            )
            .exec(db)
            .await?;
        Ok(())
    }

    pub async fn upsert(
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
    ) -> crate::Result<()> {
        let db = super::get_connect().await;
        let time = chrono::Local::now().timestamp_millis();
        Self::upsert_in_db(
            db.deref(),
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
            time,
        )
        .await
    }

    /// 删除100条以后的阅读历史记录
    pub async fn delete_old_records() -> crate::Result<()> {
        let db = super::get_connect().await;
        // 先获取最新的100条记录
        let records = Entity::find()
            .order_by(Column::LastReadAt, Order::Desc)
            .limit(100)
            .all(db.deref())
            .await?;

        if records.len() < 100 {
            return Ok(());
        }

        // 获取第100条记录的时间
        let cutoff_time = records.last().unwrap().last_read_at;

        // 删除这个时间点之前的记录
        Entity::delete_many()
            .filter(Column::LastReadAt.lt(cutoff_time))
            .exec(db.deref())
            .await?;

        Ok(())
    }

    pub async fn delete_all() -> crate::Result<()> {
        let db = super::get_connect().await;
        Entity::delete_many().exec(db.deref()).await?;
        Ok(())
    }

    pub async fn delete_by_novel_id(novel_id: &str) -> crate::Result<()> {
        let db = super::get_connect().await;
        Entity::delete_by_id(novel_id).exec(db.deref()).await?;
        Ok(())
    }
}

fn sanitize_page_bounds(offset: i32, limit: i32) -> Option<(u64, u64)> {
    if limit <= 0 {
        return None;
    }
    let safe_offset = u64::try_from(offset.max(0)).unwrap_or(0);
    let safe_limit = u64::try_from(limit).unwrap_or(0);
    Some((safe_offset, safe_limit))
}

#[cfg(test)]
mod tests {
    use super::sanitize_page_bounds;

    #[test]
    fn sanitize_page_bounds_clamps_offset_and_rejects_non_positive_limit() {
        assert_eq!(sanitize_page_bounds(0, 0), None);
        assert_eq!(sanitize_page_bounds(10, -5), None);
        assert_eq!(sanitize_page_bounds(-3, 20), Some((0, 20)));
        assert_eq!(sanitize_page_bounds(5, 25), Some((5, 25)));
    }

    #[tokio::test]
    async fn upsert_in_db_inserts_and_updates_without_duplicating_rows() {
        use super::Entity;
        use sea_orm::{ConnectionTrait, Database, EntityTrait, Schema};
        let db = Database::connect("sqlite::memory:").await.unwrap();
        let schema = Schema::new(db.get_database_backend());
        let stmt = db
            .get_database_backend()
            .build(&schema.create_table_from_entity(Entity));
        db.execute(stmt).await.unwrap();

        Entity::upsert_in_db(&db, "1", "书名", "v1", "第一卷", "c1", "第一章", 0, 1, "a.jpg", "作者", 100)
            .await
            .unwrap();
        Entity::upsert_in_db(&db, "1", "书名", "v1", "第一卷", "c2", "第二章", 1, 5, "b.jpg", "作者", 200)
            .await
            .unwrap();

        let rows = Entity::find().all(&db).await.unwrap();
        assert_eq!(rows.len(), 1);
        assert_eq!(rows[0].chapter_id, "c2");
        assert_eq!(rows[0].progress_page, 5);
        assert_eq!(rows[0].last_read_at, 200);
        assert_eq!(rows[0].cover, "b.jpg");
    }
}
