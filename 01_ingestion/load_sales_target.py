import io, uuid, time
import pandas as pd
from sqlalchemy import text
from sqlalchemy.dialects.postgresql import UUID
from connectors.gdrive_connector import list_files_in_folder, download_file_as_bytes
from db_utils import add_metadata, get_engine

FOLDER_ID = '1CVctAuJVxdYK1Ao6H2hjaT1IAvxM1TWk'
TABLE = 'sales_target_versions'


def get_loaded_sheets(engine):
    
    with engine.connect() as conn:
        rows = conn.execute(text(
            "SELECT DISTINCT source_file, sheet_name FROM raw.sales_target_versions"))
        return {(r[0], r[1]) for r in rows}


def write_log(engine, batch_id, source, rows, status, duration, error=None):
    
    with engine.begin() as conn:
        conn.execute(text("""
            INSERT INTO raw.ingest_log
                (batch_id, source_name, source_file, source_platform,
                 rows_loaded, status, duration_sec, error_message)
            VALUES (:bid, :sn, :sf, 'google_drive', :rl, :st, :dur, :err)
        """), dict(bid=batch_id, sn=TABLE, sf=source, rl=rows,
                   st=status, dur=duration, err=error))


def run():
    batch_id = str(uuid.uuid4())
    engine = get_engine()
    loaded = get_loaded_sheets(engine)
    total = 0

    for f in list_files_in_folder(FOLDER_ID):
        
        if 'target' not in f['name'].lower():
            continue
        print('FILE:', f['name'])

        
        xls = pd.ExcelFile(io.BytesIO(download_file_as_bytes(f['id'])))

        for sheet in xls.sheet_names:
            df = xls.parse(sheet)

            
            if 'plan_version' not in df.columns:
                print(f'  BỎ QUA : {sheet} (không phải sheet dữ liệu)')
                continue

            
            if (f['name'], sheet) in loaded:
                print(f'  ĐÃ NẠP : {sheet} (bỏ qua, không nạp trùng)')
                continue

            source = f"{f['name']} [{sheet}]"
            start = time.time()
            try:
                df = add_metadata(df, f['name'], 'google_drive', batch_id)
                df['sheet_name'] = sheet
                df.to_sql(TABLE, engine, schema='raw', if_exists='append',
                          index=False, dtype={'batch_id': UUID(as_uuid=False)})
            except Exception as e:
                err = str(getattr(e, 'orig', e)).split('\n')[0]
                print(f'  LỖI    : {sheet} - {err}')
                write_log(engine, batch_id, source, 0, 'FAILED',
                          round(time.time() - start, 2), err)
                continue

            dur = round(time.time() - start, 2)
            print(f'  OK     : {sheet} -> raw.{TABLE} ({len(df)} dòng, {dur}s)')
            write_log(engine, batch_id, source, len(df), 'SUCCESS', dur)
            total += len(df)

    print(f'\nXong: {total} dòng đã nạp')


if __name__ == '__main__':
    run()