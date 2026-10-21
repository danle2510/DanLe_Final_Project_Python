import uuid, time
from datetime import datetime
import sys; sys.path.append('..')
from connectors.gdrive_connector import list_files_in_folder, download_file_as_bytes
from utils.file_parser import parse_file
from db_utils import add_metadata, load_to_bronze, get_engine
from sqlalchemy import text

FOLDER_ID = '1CVctAuJVxdYK1Ao6H2hjaT1IAvxM1TWk'  # Lấy từ URL của folder
TABLE_NAME = 'sales_transactions'

def run():
    batch_id = str(uuid.uuid4())
    start    = time.time()
    engine   = get_engine()

    files = list_files_in_folder(FOLDER_ID)
    print(f'Tìm thấy {len(files)} file(s) trong folder')

    total_loaded = 0
    for f in files:
        if not f['name'].endswith('sales_transactions.csv'):
            continue
        try:
            raw_bytes = download_file_as_bytes(f['id'])
            df = parse_file(raw_bytes, f['name'])
            df = add_metadata(df, f['name'], 'google_drive', batch_id)
            rows = load_to_bronze(df, TABLE_NAME, if_exists='append')
            total_loaded += rows
            print(f'  OK: {f["name"]} — {rows} dòng')

            # Ghi log thành công
            with engine.begin() as conn:
                conn.execute(text(
                    'INSERT INTO raw.ingest_log (batch_id, source_name, source_file,'
                    ' source_platform, rows_loaded, status, duration_sec)'
                    ' VALUES (:bid, :sn, :sf, :sp, :rl, :st, :dur)'
                ), dict(bid=batch_id, sn=TABLE_NAME, sf=f['name'],
                        sp='google_drive', rl=rows, st='SUCCESS',
                        dur=round(time.time()-start,2)))
        except Exception as e:
            print(f'  LỖI: {f["name"]} — {e}')
            # Ghi log lỗi (tương tự, status='FAILED', error_message=str(e))

    print(f'Tổng cộng: {total_loaded} dòng đã load')

if __name__ == '__main__':
    run()
