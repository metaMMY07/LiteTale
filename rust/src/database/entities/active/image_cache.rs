use crate::database;
use sea_orm::{prelude::*, IntoActiveModel};
use serde::{Deserialize, Serialize};
use std::ops::Deref;

#[derive(Clone, Debug, PartialEq, Eq, DeriveEntityModel, Serialize, Deserialize)]
#[sea_orm(table_name = "image_cache")]
pub struct Model {
    #[sea_orm(primary_key, auto_increment = false)]
    pub img_url: String,
    pub url_md5: String,
    pub width: i32,
    pub height: i32,
    pub file_size: i64,
    pub download_time: i64,
}

#[derive(Copy, Clone, Debug, EnumIter, DeriveRelation)]
pub enum Relation {}

impl ActiveModelBehavior for ActiveModel {}

pub(super) mod migrations {
    pub(crate) mod m000001_create_table_image_cache {
        use sea_orm::{ConnectionTrait, Schema};
        use sea_orm_migration::{MigrationName, MigrationTrait, SchemaManager};

        pub struct Migration;

        impl MigrationName for Migration {
            fn name(&self) -> &str {
                "m000001_create_table_image_cache"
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

    pub(crate) mod m000002_idx_image_cache_url_md5 {
        use sea_orm::sea_query::Index;
        use sea_orm::EntityName;
        use sea_orm_migration::{MigrationName, MigrationTrait, SchemaManager};

        pub struct Migration;

        impl MigrationName for Migration {
            fn name(&self) -> &str {
                "m000002_idx_image_cache_url_md5"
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
                            .name("idx_image_cache_url_md5")
                            .table(super::super::Entity.table_ref())
                            .col(super::super::Column::UrlMd5)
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

pub(crate) async fn save_image_cache_in_db(
    db: &DatabaseConnection,
    model: Model,
) -> Result<(), DbErr> {
    Entity::insert(model.into_active_model())
        .on_conflict(
            sea_orm::sea_query::OnConflict::column(Column::ImgUrl)
                .update_columns([
                    Column::UrlMd5,
                    Column::Width,
                    Column::Height,
                    Column::FileSize,
                    Column::DownloadTime,
                ])
                .to_owned(),
        )
        .exec(db)
        .await?;
    Ok(())
}

pub(crate) async fn delete_by_url_list_in_db(
    db: &DatabaseConnection,
    url_list: Vec<String>,
) -> Result<(), DbErr> {
    if url_list.is_empty() {
        return Ok(());
    }
    for chunk in url_list.chunks(500) {
        Entity::delete_many()
            .filter(Column::ImgUrl.is_in(chunk.to_vec()))
            .exec(db)
            .await?;
    }
    Ok(())
}

impl Entity {
    pub async fn expired_images(time: i64) -> Result<Vec<Model>, DbErr> {
        let db = active_db()?.lock().await;
        let expired_records = Self::find()
            .filter(Column::DownloadTime.lt(time))
            .all(db.deref())
            .await?;
        Ok(expired_records)
    }

    pub async fn find_by_url(img_url: &str) -> Result<Option<Model>, DbErr> {
        let db = active_db()?.lock().await;
        if let Some(cache) = Self::find_by_id(img_url.to_string())
            .one(db.deref())
            .await?
        {
            Ok(Some(cache))
        } else {
            Ok(None)
        }
    }

    pub async fn save_image_cache(model: Model) -> Result<(), DbErr> {
        let db = active_db()?.lock().await;
        save_image_cache_in_db(db.deref(), model).await
    }

    pub async fn delete_by_url_list(url_list: Vec<String>) -> Result<(), DbErr> {
        if url_list.is_empty() {
            return Ok(());
        }
        let db = active_db()?.lock().await;
        delete_by_url_list_in_db(db.deref(), url_list).await
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use sea_orm::{ConnectionTrait, Database};

    #[tokio::test]
    async fn save_upserts_and_delete_handles_empty_and_chunked_lists() {
        let db = Database::connect("sqlite::memory:").await.unwrap();
        db.execute_unprepared(
            "CREATE TABLE image_cache (img_url TEXT PRIMARY KEY NOT NULL, url_md5 TEXT NOT NULL, width INTEGER NOT NULL, height INTEGER NOT NULL, file_size INTEGER NOT NULL, download_time INTEGER NOT NULL)",
        )
        .await
        .unwrap();

        let first = Model {
            img_url: "https://example.com/1.jpg".into(),
            url_md5: "aaa".into(),
            width: 100,
            height: 200,
            file_size: 10,
            download_time: 1,
        };
        save_image_cache_in_db(&db, first).await.unwrap();
        let updated = Model {
            img_url: "https://example.com/1.jpg".into(),
            url_md5: "bbb".into(),
            width: 300,
            height: 400,
            file_size: 20,
            download_time: 2,
        };
        save_image_cache_in_db(&db, updated).await.unwrap();
        let row = Entity::find_by_id("https://example.com/1.jpg".to_string())
            .one(&db)
            .await
            .unwrap()
            .unwrap();
        assert_eq!(row.url_md5, "bbb");
        assert_eq!(row.file_size, 20);

        delete_by_url_list_in_db(&db, Vec::new()).await.unwrap();
        let mut urls = Vec::with_capacity(650);
        for i in 0..650 {
            let url = format!("https://example.com/bulk-{i}.jpg");
            save_image_cache_in_db(
                &db,
                Model {
                    img_url: url.clone(),
                    url_md5: format!("{i}"),
                    width: 1,
                    height: 1,
                    file_size: 1,
                    download_time: 1,
                },
            )
            .await
            .unwrap();
            urls.push(url);
        }
        delete_by_url_list_in_db(&db, urls).await.unwrap();
        let remaining = Entity::find().all(&db).await.unwrap();
        assert_eq!(remaining.len(), 1);
    }
}
