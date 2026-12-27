use std::ops::Deref;

use sea_orm::entity::prelude::*;
use sea_orm::ActiveValue::Set;
use sea_orm::ConnectionTrait;

#[derive(Clone, Debug, PartialEq, DeriveEntityModel)]
#[sea_orm(table_name = "cookie")]
pub struct Model {
    #[sea_orm(primary_key)]
    pub domain: String,
    #[sea_orm(primary_key)]
    pub name: String,
    pub value: String,
    pub path: String,
    pub expires: Option<i64>,
    pub secure: Option<bool>,
    pub http_only: Option<bool>,
}

#[derive(Copy, Clone, Debug, EnumIter, DeriveRelation)]
pub enum Relation {}

impl ActiveModelBehavior for ActiveModel {}

impl Entity {
    pub async fn find_by_domain(domain: &str) -> crate::Result<Vec<Model>> {
        let db = super::get_connect().await;
        Ok(Entity::find()
            .filter(Column::Domain.eq(domain))
            .all(db.deref())
            .await?)
    }

    pub(crate) async fn save_or_update_cookie_in_db(
        db: &impl ConnectionTrait,
        cookie: Model,
    ) -> crate::Result<()> {
        let model = ActiveModel {
            domain: Set(cookie.domain),
            name: Set(cookie.name),
            value: Set(cookie.value),
            path: Set(cookie.path),
            expires: Set(cookie.expires),
            secure: Set(cookie.secure),
            http_only: Set(cookie.http_only),
        };
        Entity::insert(model)
            .on_conflict(
                sea_orm::sea_query::OnConflict::columns([Column::Domain, Column::Name])
                    .update_columns([
                        Column::Value,
                        Column::Path,
                        Column::Expires,
                        Column::Secure,
                        Column::HttpOnly,
                    ])
                    .to_owned(),
            )
            .exec(db)
            .await?;
        Ok(())
    }

    pub async fn save_or_update_cookie(cookie: Model) -> crate::Result<()> {
        let db = super::get_connect().await;
        Self::save_or_update_cookie_in_db(db.deref(), cookie).await
    }

    pub async fn delete_by_domain(domain: &str) -> crate::Result<()> {
        let db = super::get_connect().await;
        Entity::delete_many()
            .filter(Column::Domain.eq(domain))
            .exec(db.deref())
            .await?;
        Ok(())
    }

    pub async fn exists(name: &str) -> crate::Result<bool> {
        let db = super::get_connect().await;
        let exists = Entity::find()
            .filter(Column::Name.eq(name))
            .count(db.deref())
            .await?;
        Ok(exists > 0)
    }

    pub async fn delete_all() -> crate::Result<()> {
        let db = super::get_connect().await;
        Entity::delete_many().exec(db.deref()).await?;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use sea_orm::{Database, Schema};

    #[tokio::test]
    async fn save_or_update_cookie_overwrites_existing_cookie_fields() {
        let db = Database::connect("sqlite::memory:").await.unwrap();
        let backend = db.get_database_backend();
        let stmt = backend.build(&Schema::new(backend).create_table_from_entity(Entity));
        db.execute(stmt).await.unwrap();

        Entity::save_or_update_cookie_in_db(
            &db,
            Model {
                domain: "www.wenku8.net".to_string(),
                name: "PHPSESSID".to_string(),
                value: "old".to_string(),
                path: "/".to_string(),
                expires: Some(100),
                secure: Some(false),
                http_only: Some(false),
            },
        )
        .await
        .unwrap();

        Entity::save_or_update_cookie_in_db(
            &db,
            Model {
                domain: "www.wenku8.net".to_string(),
                name: "PHPSESSID".to_string(),
                value: "new".to_string(),
                path: "/modules".to_string(),
                expires: Some(200),
                secure: Some(true),
                http_only: Some(true),
            },
        )
        .await
        .unwrap();

        let rows = Entity::find().all(&db).await.unwrap();
        assert_eq!(rows.len(), 1);
        let row = &rows[0];
        assert_eq!(row.value, "new");
        assert_eq!(row.path, "/modules");
        assert_eq!(row.expires, Some(200));
        assert_eq!(row.secure, Some(true));
        assert_eq!(row.http_only, Some(true));
    }
}
