import uuid, time
import sys; sys.path.append('..')
from connectors.gdrive_connector import list_files_in_folder, download_file_as_bytes
from utils.file_parser import parse_file
from db_utils import add_metadata, load_to_bronze, get_engine
from sqlalchemy import text

FOLDER_ID = '1CVctAuJVxdYK1Ao6H2hjaT1IAvxM1TWk'
SUPPORTED = ('.csv', '.xlsx', '.xls', '.xlsb')


def get_table_name(filename):
    name_no_ext = filename.rsplit('.', 1)[0]
    return name_no_ext.split('_', 1)[1].lower()


def write_log(engine, batch_id, table, filename, rows, status, duration, error=None):
    with engine.begin() as conn:
        conn.execute(text("""
            INSERT INTO raw.ingest_log
                (batch_id, source_name, source_file, source_platform,
                 rows_loaded, status, duration_sec, error_message)
            VALUES (:bid, :sn, :sf, 'google_drive', :rl, :st, :dur, :err)
        """), dict(bid=batch_id, sn=table, sf=filename, rl=rows,
                   st=status, dur=duration, err=error))


def get_loaded_files(engine):
    with engine.connect() as conn:
        result = conn.execute(text(
            "SELECT DISTINCT source_file FROM raw.ingest_log WHERE status = 'SUCCESS'"
        ))
        return {row[0] for row in result}


def load_one_file(engine, f, batch_id):
    filename = f['name']
    table = get_table_name(filename)
    start = time.time()
    try:
        raw_bytes = download_file_as_bytes(f['id'])
        df = parse_file(raw_bytes, filename)
        df = add_metadata(df, filename, 'google_drive', batch_id)
        rows = load_to_bronze(df, table, if_exists='append')
    except Exception as e:
        short_error = str(getattr(e, 'orig', e)).split('\n')[0]
        print(f'  LOI  : {filename} - {short_error}')
        write_log(engine, batch_id, table, filename, 0, 'FAILED',
                  round(time.time() - start, 2), short_error)
        return 0
    duration = round(time.time() - start, 2)
    print(f'  OK   : {filename} -> bronze.{table} ({rows} dong, {duration}s)')
    write_log(engine, batch_id, table, filename, rows, 'SUCCESS', duration)
    return rows


def run():
    batch_id = str(uuid.uuid4())
    engine = get_engine()
    files = list_files_in_folder(FOLDER_ID)
    files = [f for f in files if f['name'].lower().endswith(SUPPORTED)]
    skip = get_loaded_files(engine)
    files = [f for f in files if f['name'] not in skip]
    print(f'Bo qua (da nap): {sorted(skip)}')
    print(f'Can nap {len(files)} file\n')
    total, failed = 0, 0
    for f in files:
        rows = load_one_file(engine, f, batch_id)
        total += rows
        if rows == 0:
            failed += 1
    print(f'\nXong: {total} dong, {len(files) - failed} file OK, {failed} file loi')


if __name__ == '__main__':
    run()
