use crate::database;
use sea_orm::{prelude::*, IntoActiveModel};
use serde::{Deserialize, Serialize};
use std::ops::Deref;

#[derive(Clone, Debug, PartialEq, Eq, DeriveEntityModel, Serialize, Deserialize)]
#[sea_orm(table_name = "chapter_cache")]
pub struct Model {
    #[sea_orm(primary_key, auto_increment = false)]
    pub aid: String,
    #[sea_orm(primary_key, auto_increment = false)]
    pub cid: String,
    pub content: String,
    pub download_time: i64,
}

#[derive(Copy, Clone, Debug, EnumIter, DeriveRelation)]
pub enum Relation {}

impl ActiveModelBehavior for ActiveModel {}

pub(super) mod migrations {
    pub(crate) mod m000001_create_table_chapter_cache {
        use sea_orm::{ConnectionTrait, Schema};
        use sea_orm_migration::{MigrationName, MigrationTrait, SchemaManager};

        pub struct Migration;

        impl MigrationName for Migration {
            fn name(&self) -> &str {
                "m000001_create_table_chapter_cache"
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

    pub(crate) mod m000002_idx_chapter_cache_aid_cid {
        use sea_orm::sea_query::Index;
        use sea_orm::EntityName;
        use sea_orm_migration::{MigrationName, MigrationTrait, SchemaManager};

        pub struct Migration;

        impl MigrationName for Migration {
            fn name(&self) -> &str {
                "m000002_idx_chapter_cache_aid"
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
                            .name("idx_chapter_cache_aid")
                            .table(super::super::Entity.table_ref())
                            .col(super::super::Column::Aid)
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
}

fn active_db() -> Result<&'static tokio::sync::Mutex<DatabaseConnection>, DbErr> {
    database::ACTIVE_DB_CONNECT
        .get()
        .ok_or_else(|| DbErr::Custom("active database is not initialized".into()))
}

pub(crate) async fn get_chapter_content_in_db(
    db: &DatabaseConnection,
    aid: &str,
    cid: &str,
) -> Result<Option<Model>, DbErr> {
    Entity::find()
        .filter(Column::Aid.eq(aid))
        .filter(Column::Cid.eq(cid))
        .one(db)
        .await
}

pub(crate) async fn save_chapter_content_in_db(
    db: &DatabaseConnection,
    aid: String,
    cid: String,
    content: String,
    download_time: i64,
) -> Result<(), DbErr> {
    let model = Model {
        aid,
        cid,
        content,
        download_time,
    };
    Entity::insert(model.into_active_model())
        .on_conflict(
            sea_orm::sea_query::OnConflict::columns(vec![Column::Aid, Column::Cid])
                .update_column(Column::Content)
                .update_column(Column::DownloadTime)
                .to_owned(),
        )
        .exec(db)
        .await?;
    Ok(())
}

pub(crate) async fn delete_expired_chapters_in_db(
    db: &DatabaseConnection,
    time: i64,
) -> Result<(), DbErr> {
    Entity::delete_many()
        .filter(Column::DownloadTime.lt(time))
        .exec(db)
        .await?;
    Ok(())
}

impl Entity {
    pub async fn get_chapter_content(aid: &str, cid: &str) -> Result<Option<Model>, DbErr> {
        let db = active_db()?.lock().await;
        get_chapter_content_in_db(db.deref(), aid, cid).await
    }

    /// 保存章节内容
    pub async fn save_chapter_content(
        aid: String,
        cid: String,
        content: String,
    ) -> Result<(), DbErr> {
        let db = active_db()?.lock().await;
        save_chapter_content_in_db(db.deref(), aid, cid, content, chrono::Utc::now().timestamp())
            .await
    }

    /// 删除过期章节
    pub async fn delete_expired_chapters(time: i64) -> Result<(), DbErr> {
        let db = active_db()?.lock().await;
        delete_expired_chapters_in_db(db.deref(), time).await
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use sea_orm::{ConnectionTrait, Database};

    #[tokio::test]
    async fn upsert_updates_content_and_delete_expired_keeps_fresh_rows() {
        let db = Database::connect("sqlite::memory:").await.unwrap();
        db.execute_unprepared(
            "CREATE TABLE chapter_cache (aid TEXT NOT NULL, cid TEXT NOT NULL, content TEXT NOT NULL, download_time INTEGER NOT NULL, PRIMARY KEY (aid, cid))",
        )
        .await
        .unwrap();

        save_chapter_content_in_db(&db, "1".into(), "10".into(), "old".into(), 100)
            .await
            .unwrap();
        save_chapter_content_in_db(&db, "1".into(), "10".into(), "new".into(), 200)
            .await
            .unwrap();
        save_chapter_content_in_db(&db, "1".into(), "20".into(), "expired".into(), 50)
            .await
            .unwrap();

        let updated = get_chapter_content_in_db(&db, "1", "10")
            .await
            .unwrap()
            .unwrap();
        assert_eq!(updated.content, "new");
        assert_eq!(updated.download_time, 200);

        delete_expired_chapters_in_db(&db, 150).await.unwrap();
        assert!(get_chapter_content_in_db(&db, "1", "10")
            .await
            .unwrap()
            .is_some());
        assert!(get_chapter_content_in_db(&db, "1", "20")
            .await
            .unwrap()
            .is_none());
    }
}
