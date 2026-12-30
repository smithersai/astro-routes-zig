# astro-routes-zig

Preview the URL Astro requests during a static build and the file it writes.
Find two routes that would write the same file or share a request URL.
Keep Astro for discovering routes, expanding parameters and rendering.

## Plan a page and an endpoint

Use Linux x86-64 with Git and Zig 0.17.1. Start in an empty directory.
The first build fetches the pinned public
[node-path-zig](https://github.com/smithersai/node-path-zig/tree/a02ce9a0a51dfc0e0b524fe789bb86c73ceba554)
dependency. The resulting program needs no JavaScript runtime.

```sh
git clone --branch main https://github.com/smithersai/astro-routes-zig.git
cp -R astro-routes-zig/examples/consumer ./consumer
cd consumer
zig build
./zig-out/bin/astro-example
```

Expected output

```json
{"plans":[{"url":"/docs/guide/","file":"guide/index.html"},{"url":"/docs/schema.json","file":"schema.json"}],"conflict":null}
```

In `main.zig`, change `/guide` to `/intro`. Repeat the last two commands.
The first URL becomes `/docs/intro/` and the file becomes `intro/index.html`.
The endpoint stays unchanged. Restore `/guide` and rebuild to verify the original result.

## Check a batch

From the consumer directory, run the following commands.

```sh
cd ../astro-routes-zig
zig build
printf '%s\n' '[{"pathname":"/x"},{"pathname":"/x/"}]' | ./zig-out/bin/astro-routes
```

Both pages target the same file. The indexes are zero-based. For a URL-only
conflict try `[{"pathname":"/404"},{"pathname":"/404/"}]`. Both request
`/404/` but write different files. The reported kind is `duplicate_url`.

```json
{"plans":[{"url":"/x/","file":"x/index.html"},{"url":"/x/","file":"x/index.html"}],"conflict":{"earlier":0,"later":1,"kind":"duplicate"}}
```

The command reads one JSON array per line and prints one result per line.
Pass routes for a single output directory together. A conflict is data in a
successful result. To fail a build, require `plans` and a null `conflict` in
every response. Empty arrays succeed. Invalid input such as
`[{"pathname":"relative"}]` returns `{"error":"InvalidPath","index":0}` and the next
line is still processed. Each batch can have up to 4,096 routes. A line
over 1 MiB ends the process with a nonzero exit status. Routes in separate
batches are independent. For larger sites, collect all the plans in Zig and
call `audit` once so collisions between batches remain visible.

## Route fields

| Field | Default | Meaning |
|---|---|---|
| `pathname` | Required | Decoded route path, excluding the deployment base. Use `""` or `"/"` for the home page. |
| `base` | `"/"` | Site prefix, such as `"/docs"`. Appears only in the URL. |
| `type` | `"page"` | Also accepts `"redirect"`, `"fallback"` and `"endpoint"`. |
| `format` | `"directory"` | Use `"file"` for flat HTML files or `"preserve"` to follow `isIndex`. |
| `isIndex` | Omitted | With `preserve`, explicitly set this to true or false for every non-endpoint. |
| `trailingSlash` | `"ignore"` | Also accepts `"always"` and `"never"`. Controls request paths. |

Use option names as strings and `isIndex` as a JSON boolean.
The default format writes `/news` to `news/index.html` and `/404` to
`404.html`. Endpoints keep the supplied file name. With the default format,
Astro 7.3.5 writes `/3xx` to `3xx/index.html`. This library follows Astro
7.4.14 and 7.5.2, which write `3xx.html`.

Use absolute UTF-8 paths with one slash between components. A page may end
with a slash. An endpoint needs a file name. Omit dot segments, control bytes,
backslashes, colons, queries and fragments. Base components allow ASCII letters,
digits and `-._~`. Each input path is limited to 64 KiB and 256 components.
A literal `%2F` becomes `%252F` in the URL and stays `%2F` in the file.
The planner performs no disk access. It makes no promise that a target volume
supports a particular length, normalization form or case distinction.

## Zig API

See [the consumer](examples/consumer/main.zig) for a complete call.
`plan(allocator, route)` returns an owned `Plan`. Release both fields with
`defer result.deinit(allocator);` or use an arena for the batch.
`audit(allocator, plans)` returns the first conflict in insertion order. File
conflicts have priority over URL conflicts on the same incoming route. All
plans remain available. The caller chooses how to resolve the collision.

For file names alone, `conflicts.first(allocator, files)` borrows validated relative file names
during the call. It finds the earliest incoming conflict, including a
`file_as_directory` conflict such as `api` and `api/status/index.html`
in either order. It compares exact bytes. Neither function inspects public assets,
symlinks or existing files. URL comparison uses exact encoded pathnames.

## Verify

From the repository root, run the following. The last command also needs
Node 24.22.2, curl, tar, sha256sum and public npm registry access.
It checks the six pinned archive digests before loading the reference code
in a temporary directory. It compares disk paths with three Astro versions
and URLs with the two versions that export a URL helper.

```sh
zig fmt --check build.zig build.zig.zon src tests examples
zig build test --summary all
zig build test -Doptimize=ReleaseSafe --summary all
bash tests/starter.sh
zig build
bash tests/streams.sh ./zig-out/bin/astro-routes
bash tests/compare.sh
```

## Update and roll back

Record `git rev-parse HEAD` and keep local changes separate. On a clean
checkout run `git pull --ff-only origin main`, read [the changelog](CHANGELOG.md)
and repeat the checks above. To return to the previous version run
`git switch --detach <saved-commit>`, substituting the recorded commit.
Rebuild both programs. The consumer references its sibling checkout.
Use `git switch main` when ready to return to the branch.
