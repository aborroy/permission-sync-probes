# Permission sync probes for Nextcloud and XWiki

Small, throwaway test setups that answer two questions for an index that lives outside Nextcloud and XWiki:

- Who can read this document?
- What changed or was deleted?

Each probe starts the tool in Docker, seeds users, groups and access rules, and calls its APIs.
They were written to design connectors for [App for OpenArch](https://github.com/AlfrescoLabs/content-lake-app),
which feeds content and permissions into [Hyland OpenArch](https://github.com/Hyland/OpenArch).

| Folder | Tool | What it shows |
| --- | --- | --- |
| [nextcloud](nextcloud/README.md) | Nextcloud 31 | A small app that returns the checked readers of a file and records node, share and group events |
| [xwiki](xwiki/README.md) | XWiki 18.4.8 | What REST gives for rights rules and changes, and how notifications report page deletes |

## Requirements

- Docker
- bash, curl and python3

The probes use fixed test passwords and open ports on localhost. Run them only on your own machine, and
remove the containers when you are done (each README has the command).

## Status

These are probes, not products. They are not maintained as libraries, and they are not official Hyland
products.

## License

[Apache License 2.0](LICENSE)
