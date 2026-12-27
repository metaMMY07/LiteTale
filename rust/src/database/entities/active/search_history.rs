use super::get_connect;
use sea_orm::entity::prelude::*;
use sea_orm::{ActiveValue::Set, QueryOrder, QuerySelect};
use serde::{Deserialize, Serialize};
use std::ops::Deref;

#[derive(Clone, Debug, PartialEq, DeriveEntityModel, Serialize, Deserialize)]
#[sea_orm(table_name = "search_history")]
pub struct Model {
    #[sea_orm(primary_key, auto_increment = false)]
    pub search_type: String,
    #[sea_orm(primary_key, auto_increment = false)]
    pub search_key: String,
    pub search_time: i64,
}

#[derive(Copy, Clone, Debug, EnumIter, DeriveRelation)]
pub enum Relation {}

impl ActiveModelBehavior for ActiveModel {}

impl Entity {
    /// 按照时间倒序获取所有搜索记录
    pub async fn list_all() -> crate::Result<Vec<Model>> {
        let db = get_connect().await;
        Ok(Entity::find()
            .order_by_desc(Column::SearchTime)
            .all(db.deref())
            .await?)
    }

    /// 按照时间倒序获取指定类型的搜索记录
    pub async fn list_by_type(search_type: &str) -> crate::Result<Vec<Model>> {
        let db = get_connect().await;
        Ok(Entity::find()
            .filter(Column::SearchType.eq(search_type))
            .order_by_desc(Column::SearchTime)
            .all(db.deref())
            .await?)
    }

    /// 删除100条以后的记录
    pub async fn delete_old_records() -> crate::Result<()> {
        let db = get_connect().await;
        // 先获取第100条记录的时间
        let records = Entity::find()
            .order_by_desc(Column::SearchTime)
            .limit(100)
            .all(db.deref())
            .await?;

        if records.len() < 100 {
            return Ok(());
        }

        // 获取第100条记录的时间
        let cutoff_time = records.last().unwrap().search_time;

        // 删除这个时间点之前的记录
        Entity::delete_many()
            .filter(Column::SearchTime.lt(cutoff_time))
            .exec(db.deref())
            .await?;

        Ok(())
    }

    pub(crate) async fn save_or_update_in_db(
        db: &impl ConnectionTrait,
        search_type: String,
        search_key: String,
        now: i64,
    ) -> crate::Result<()> {
        let model = ActiveModel {
            search_type: Set(search_type),
            search_key: Set(search_key),
            search_time: Set(now),
        };
        Entity::insert(model)
            .on_conflict(
                sea_orm::sea_query::OnConflict::columns([Column::SearchType, Column::SearchKey])
                    .update_column(Column::SearchTime)
                    .to_owned(),
            )
            .exec(db)
            .await?;

        Ok(())
    }

    /// 保存或更新搜索记录
    pub async fn save_or_update(search_type: String, search_key: String) -> crate::Result<()> {
        let db = get_connect().await;
        let now = chrono::Utc::now().timestamp();
        Self::save_or_update_in_db(db.deref(), search_type, search_key, now).await
    }
}

pub(super) mod migrations {
    pub(crate) mod m000001_create_table_search_history {
        use sea_orm::{ConnectionTrait, Schema};
        use sea_orm_migration::{MigrationName, MigrationTrait, SchemaManager};

        pub struct Migration;

        impl MigrationName for Migration {
            fn name(&self) -> &str {
                "m000001_create_table_search_history"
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

    pub(crate) mod m000002_idx_search_history_time {
        use sea_orm::sea_query::Index;
        use sea_orm::EntityName;
        use sea_orm_migration::{MigrationName, MigrationTrait, SchemaManager};

        pub struct Migration;

        impl MigrationName for Migration {
            fn name(&self) -> &str {
                "m000002_idx_search_history_time"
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
                            .name("idx_search_history_time")
                            .table(super::super::Entity.table_ref())
                            .col(super::super::Column::SearchTime)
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

#[derive(Copy, Clone, Debug, EnumIter, DeriveRelatedEntity)]
pub enum RelatedEntity {}

#[cfg(test)]
mod tests {
    use super::Entity;
    use sea_orm::{ConnectionTrait, Database, EntityTrait, Schema};

    #[tokio::test]
    async fn save_or_update_in_db_upserts_without_duplicating_rows() {
        let db = Database::connect("sqlite::memory:").await.unwrap();
        let schema = Schema::new(db.get_database_backend());
        let stmt = db
            .get_database_backend()
            .build(&schema.create_table_from_entity(Entity));
        db.execute(stmt).await.unwrap();

        Entity::save_or_update_in_db(&db, "articlename".to_string(), "魔法".to_string(), 100)
            .await
            .unwrap();
        Entity::save_or_update_in_db(&db, "articlename".to_string(), "魔法".to_string(), 250)
            .await
            .unwrap();

        let rows = Entity::find().all(&db).await.unwrap();
        assert_eq!(rows.len(), 1);
        assert_eq!(rows[0].search_time, 250);
    }
}
