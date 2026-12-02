# Postman

The requests of every Premisave microservice in one collection, and the environment that goes with them.

| File | What it is |
|---|---|
| `premisave-backend.postman_collection.json` | Every service in one collection, including the wallet commercial API |
| `premisave-local.postman_environment.json` | The environment of that collection |

## Use

1. In Postman choose Import and select the collection and its environment.
2. Select the **Premisave Local** environment and fill in `email` and `password`. The collection description lists the port of every service.
3. Run **Auth Service > Authentication > Sign in (email and password)**. The script saves `token`; every request uses it.

## Keeping it up to date

Run this in the AI service repository, with all the repositories next to it:

```
python3 tool/postman_sync.py            # shows what is missing
python3 tool/postman_sync.py --write    # adds a request for every endpoint that has none and refreshes the copies
```
