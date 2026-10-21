import os
import pandas as pd
from dotenv import load_dotenv
from sqlalchemy import create_engine
from sqlalchemy.dialects.postgresql import UUID


load_dotenv()


def get_engine():
    return create_engine(
        f"postgresql+psycopg2://{os.getenv('DB_USER')}:{os.getenv('DB_PASSWORD')}"
        f"@{os.getenv('DB_HOST')}:{os.getenv('DB_PORT')}/{os.getenv('DB_NAME')}"
    )

def add_metadata(df, source_file, source_platform, batch_id):
    df = df.astype("string")
    df["source_file"] = source_file
    df["source_platform"] = source_platform
    df["ingested_at"] = pd.Timestamp.now()
    df["batch_id"] = batch_id
    return df


def load_to_bronze(df, table_name, if_exists="append"):
    df.to_sql(
        name=table_name,
        con=get_engine(),
        schema="bronze",
        if_exists=if_exists,
        index=False,
        dtype={"batch_id": UUID(as_uuid=False)},
    )
    return len(df)
