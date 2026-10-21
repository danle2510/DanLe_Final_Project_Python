import os
import pandas as pd
from dotenv import load_dotenv
from google.oauth2 import service_account
from googleapiclient.discovery import build


load_dotenv()
KEY_ID = os.getenv("Service_account")
FOLDER_ID = os.getenv("Folder_ID")

def get_service():
    creds = service_account.Credentials.from_service_account_file(
       KEY_ID,
       scopes = ["https://www.googleapis.com/auth/drive"])
    return build("drive", "v3", credentials=creds)


def list_files_in_folder(folder_id):
    drive = get_service()
    results = drive.files().list(
       q=f"'{folder_id}' in parents",
       fields="files(id, name, mimeType)"
    ).execute()
    return results.get("files", [])

def download_file_as_bytes(file_id):
   
    drive = get_service()
    return drive.files().get_media(fileId=file_id).execute()

files = list_files_in_folder(FOLDER_ID)    

for f in files:
    print(f["name"], f["id"])