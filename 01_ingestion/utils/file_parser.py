import io
import pandas as pd

def parse_file(content, filename):
    if filename.endswith(".csv"):
        try: 
            return pd.read_csv(io.BytesIO(content) , encoding="utf-8-sig")
        except UnicodeDecodeError:
            return pd.read_csv(io.BytesIO(conten), encoding="cp1258")
    if filename.endswith("xlsb"):
        return pd.read_excel(io.BytesIO(conten), engine="pyxlsb")

    return pd.read_excel(io.BytesIO(content))


