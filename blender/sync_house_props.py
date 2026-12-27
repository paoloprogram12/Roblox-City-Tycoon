"""Regenerate only the house rental props using the shared rental template format."""
from sync_cabin_props import sync

if __name__ == '__main__':
    sync('HouseSign')
    sync('HouseMailbox')
