-- Proofs for scripts/image-ref.sh and the action.yml wiring that uses its output.
--
-- Each proof runs the script with INPUT_* variables, as action.yml does, and reads the
-- `image-uri` it writes to $GITHUB_OUTPUT. The build itself (docker/build-push-action) is
-- delegated and not run here.
--
-- IMAGE_REF_SCRIPT points the suite at another copy of the script.

local SCRIPT = os.getenv("IMAGE_REF_SCRIPT") or (prova.root .. "/scripts/image-ref.sh")
local D = "docs/design/image-reference.md#"

local function opts(covers) return { requires = { "bash" }, covers = covers } end

-- Run the script. env: INPUT_* overrides. Returns { code, log, uri }.
local function compose(t, env)
  local dir = t:tempdir("run")
  local output = dir .. "/github_output"
  fs.write(output, "")
  local e = { GITHUB_OUTPUT = output }
  for k, v in pairs(env or {}) do e[k] = v end
  local r = shell.run({ "bash", SCRIPT }, { cwd = dir, env = e, merge_stderr = true, timeout = "10s" })
  return { code = r.code, log = r.stdout, uri = fs.read(output):match("image%-uri=([^\n]*)"), dir = dir }
end

-- ── composition ──────────────────────────────────────────────────────────────────────────────

prova.test("a registry prefixes the name", opts({ D .. "with-registry" }), function(t)
  local r = compose(t, { INPUT_IMAGE_NAME = "orders-service", INPUT_IMAGE_TAG = "1.4.2", INPUT_REGISTRY = "ghcr.io/acme" })
  t:expect(r.code, r.log):equals(0)
  t:expect(r.uri):equals("ghcr.io/acme/orders-service:1.4.2")
end)

prova.test("a trailing slash on the registry is dropped", opts({ D .. "with-registry" }), function(t)
  local r = compose(t, { INPUT_IMAGE_NAME = "app", INPUT_IMAGE_TAG = "v1", INPUT_REGISTRY = "ghcr.io/acme/" })
  t:expect(r.uri):equals("ghcr.io/acme/app:v1")
end)

prova.test("a registry with a port", opts({ D .. "with-registry" }), function(t)
  local r = compose(t, { INPUT_IMAGE_NAME = "team/app", INPUT_IMAGE_TAG = "sha-1a2b", INPUT_REGISTRY = "localhost:5000" })
  t:expect(r.code, r.log):equals(0)
  t:expect(r.uri):equals("localhost:5000/team/app:sha-1a2b")
end)

prova.test("without a registry, just name and tag", opts({ D .. "without-registry" }), function(t)
  local r = compose(t, { INPUT_IMAGE_NAME = "app", INPUT_IMAGE_TAG = "2.0.0" })
  t:expect(r.code, r.log):equals(0)
  t:expect(r.uri):equals("app:2.0.0")
  -- An empty registry input (what action.yml passes when the caller sets none) is no registry.
  t:expect(compose(t, { INPUT_IMAGE_NAME = "app", INPUT_IMAGE_TAG = "2.0.0", INPUT_REGISTRY = "" }).uri):equals("app:2.0.0")
end)

prova.test("the tag defaults to latest", opts({ D .. "default-tag" }), function(t)
  t:expect(compose(t, { INPUT_IMAGE_NAME = "app" }).uri):equals("app:latest")
  t:expect(compose(t, { INPUT_IMAGE_NAME = "app", INPUT_IMAGE_TAG = "" }).uri):equals("app:latest")
end)

-- ── refusals ─────────────────────────────────────────────────────────────────────────────────

prova.test("an empty image name fails the step", opts({ D .. "name-required" }), function(t)
  local r = compose(t, { INPUT_IMAGE_TAG = "v1" })
  t:expect(r.code):equals(1)
  t:expect(r.log):contains("image-name is required")
  t:expect(r.uri, "no reference is written"):is_nil()
end)

prova.test("references Docker accepts are accepted", opts({ D .. "accepts-docker-references" }), function(t)
  local cases = {
    -- A name carrying its own registry, with no registry input.
    { { INPUT_IMAGE_NAME = "localhost:5000/app", INPUT_IMAGE_TAG = "1" }, "localhost:5000/app:1" },
    { { INPUT_IMAGE_NAME = "localhost/app", INPUT_IMAGE_TAG = "1" }, "localhost/app:1" },
    { { INPUT_IMAGE_NAME = "Registry.Example:443/team/app", INPUT_IMAGE_TAG = "1" }, "Registry.Example:443/team/app:1" },
    -- An uppercase first part is a host (a path can't hold one), and so is a bracketed IPv6 address.
    { { INPUT_IMAGE_NAME = "MyHost/app", INPUT_IMAGE_TAG = "1" }, "MyHost/app:1" },
    { { INPUT_IMAGE_NAME = "MyHost:5000/app", INPUT_IMAGE_TAG = "1" }, "MyHost:5000/app:1" },
    { { INPUT_IMAGE_NAME = "[::1]:5000/app", INPUT_IMAGE_TAG = "1" }, "[::1]:5000/app:1" },
    { { INPUT_IMAGE_NAME = "[::1]/app", INPUT_IMAGE_TAG = "1" }, "[::1]/app:1" },
    { { INPUT_IMAGE_NAME = "app", INPUT_IMAGE_TAG = "1", INPUT_REGISTRY = "[fe80::1]:5000" }, "[fe80::1]:5000/app:1" },
    -- A registry host with uppercase letters.
    { { INPUT_IMAGE_NAME = "app", INPUT_IMAGE_TAG = "1", INPUT_REGISTRY = "MyRegistry.azurecr.io" }, "MyRegistry.azurecr.io/app:1" },
    { { INPUT_IMAGE_NAME = "app", INPUT_IMAGE_TAG = "1", INPUT_REGISTRY = "Acme.JFrog.io/docker-local" }, "Acme.JFrog.io/docker-local/app:1" },
  }
  for _, c in ipairs(cases) do
    local r = compose(t, c[1])
    t:expect(r.code, c[2] .. ": " .. r.log):equals(0)
    t:expect(r.uri):equals(c[2])
  end
end)

prova.test("names, tags and registries Docker refuses are refused by name", opts({ D .. "refuses-invalid-names" }), function(t)
  local cases = {
    { { INPUT_IMAGE_NAME = "Orders" }, "image-name 'Orders'" },
    { { INPUT_IMAGE_NAME = "my app" }, "image-name 'my app'" },
    { { INPUT_IMAGE_NAME = "app-" }, "image-name 'app-'" },
    { { INPUT_IMAGE_NAME = "app", INPUT_IMAGE_TAG = "-rc" }, "image-tag '-rc'" },
    { { INPUT_IMAGE_NAME = "app", INPUT_IMAGE_TAG = "1.0/x" }, "image-tag '1.0/x'" },
    { { INPUT_IMAGE_NAME = "app", INPUT_IMAGE_TAG = string.rep("a", 129) }, "image-tag '" },
    { { INPUT_IMAGE_NAME = "app", INPUT_REGISTRY = "ghcr.io/Acme" }, "registry 'ghcr.io/Acme'" },
    { { INPUT_IMAGE_NAME = "app", INPUT_REGISTRY = "-bad.io" }, "registry '-bad.io'" },
    { { INPUT_IMAGE_NAME = "localhost:5000/App" }, "image-name 'localhost:5000/App'" },
    { { INPUT_IMAGE_NAME = "myhost/App" }, "image-name 'myhost/App'" },
    { { INPUT_IMAGE_NAME = "[::1]:5000/App" }, "image-name '[::1]:5000/App'" },
    { { INPUT_IMAGE_NAME = "[zz]/app" }, "image-name '[zz]/app'" },
    { { INPUT_IMAGE_NAME = "localhost:5000/app", INPUT_REGISTRY = "ghcr.io" }, "image-name 'localhost:5000/app'" },
  }
  for _, c in ipairs(cases) do
    local r = compose(t, c[1])
    t:expect(r.code, c[2]):equals(1)
    t:expect(r.log, c[2]):contains(c[2])
    t:expect(r.uri, c[2] .. " wrote a reference"):is_nil()
  end
  -- The longest valid tag passes.
  t:expect(compose(t, { INPUT_IMAGE_NAME = "app", INPUT_IMAGE_TAG = string.rep("a", 128) }).code):equals(0)
end)

-- Each pair is the longest path Docker 29 accepts and one character more, measured with
-- `docker tag`. The registry host and the tag don't count toward the 255.
prova.test("a repository path is at most 255 characters after the registry host", opts({ D .. "path-length" }), function(t)
  local a = function(n) return string.rep("a", n) end
  local cases = {
    { { INPUT_IMAGE_NAME = a(247) }, { INPUT_IMAGE_NAME = a(248) } },
    { { INPUT_IMAGE_NAME = "x/" .. a(253) }, { INPUT_IMAGE_NAME = "x/" .. a(254) } },
    { { INPUT_IMAGE_NAME = "localhost:5000/" .. a(255) }, { INPUT_IMAGE_NAME = "localhost:5000/" .. a(256) } },
    { { INPUT_IMAGE_NAME = "MyHost/" .. a(255) }, { INPUT_IMAGE_NAME = "MyHost/" .. a(256) } },
    { { INPUT_IMAGE_NAME = a(255), INPUT_REGISTRY = "my.reg.io" }, { INPUT_IMAGE_NAME = a(256), INPUT_REGISTRY = "my.reg.io" } },
    { { INPUT_IMAGE_NAME = a(250), INPUT_REGISTRY = "my.reg.io/team" }, { INPUT_IMAGE_NAME = a(251), INPUT_REGISTRY = "my.reg.io/team" } },
    -- Docker Hub, by either name, reads a one-part name as library/NAME, as it does with no registry.
    { { INPUT_IMAGE_NAME = a(247), INPUT_REGISTRY = "docker.io" }, { INPUT_IMAGE_NAME = a(248), INPUT_REGISTRY = "docker.io" } },
    { { INPUT_IMAGE_NAME = a(247), INPUT_REGISTRY = "index.docker.io" }, { INPUT_IMAGE_NAME = a(248), INPUT_REGISTRY = "index.docker.io" } },
    { { INPUT_IMAGE_NAME = "docker.io/" .. a(247) }, { INPUT_IMAGE_NAME = "docker.io/" .. a(248) } },
    { { INPUT_IMAGE_NAME = "index.docker.io/" .. a(247) }, { INPUT_IMAGE_NAME = "index.docker.io/" .. a(248) } },
    { { INPUT_IMAGE_NAME = "docker.io/x/" .. a(253) }, { INPUT_IMAGE_NAME = "docker.io/x/" .. a(254) } },
  }
  for _, c in ipairs(cases) do
    local ok, over = compose(t, c[1]), compose(t, c[2])
    t:expect(ok.code, "at the cap: " .. ok.log):equals(0)
    t:expect(over.code, "over the cap"):equals(1)
    t:expect(over.log):contains("Docker allows at most 255")
    t:expect(over.uri, "no reference is written"):is_nil()
  end
end)

prova.test("an input carrying shell is refused as a name, never run", opts({ D .. "refuses-invalid-names" }), function(t)
  local probe = t:tempdir("probe")
  local marker = probe .. "/pwned"
  for _, env in ipairs({
    { INPUT_IMAGE_NAME = "app$(touch " .. marker .. ")" },
    { INPUT_IMAGE_NAME = "app", INPUT_IMAGE_TAG = "v1\"; touch " .. marker .. "; echo \"" },
    { INPUT_IMAGE_NAME = "app", INPUT_REGISTRY = "`touch " .. marker .. "`" },
  }) do
    t:expect(compose(t, env).code):equals(1)
  end
  t:expect(fs.exists(marker), "an input ran as shell code"):is_false()
end)

-- ── one reference, used twice ────────────────────────────────────────────────────────────────

prova.test("the build's tag and the image-uri output are the composed reference", opts({ D .. "one-reference" }), function(t)
  local action = fs.read(prova.root .. "/action.yml")
  local ref_at = action:find("id: ref\n", 1, true)
  local build_at = action:find("id: build\n", 1, true)
  t:expect(ref_at, "a step with id ref"):never():is_nil()
  t:expect(build_at, "a step with id build"):never():is_nil()
  t:expect(ref_at < build_at, "the reference is composed before the build"):is_true()
  t:expect(action):contains('run: bash "${GITHUB_ACTION_PATH}/scripts/image-ref.sh"')
  t:expect(action:sub(build_at)):contains("tags: ${{ steps.ref.outputs.image-uri }}")
  t:expect(action):contains("value: ${{ steps.ref.outputs.image-uri }}")
  -- The step hands the inputs over as environment variables, not interpolated into bash.
  for run in action:gmatch("run: ([^\n]+)") do
    t:expect(run):never():contains("${{")
  end
  for _, var in ipairs({ "INPUT_IMAGE_NAME: ${{ inputs.image-name }}", "INPUT_IMAGE_TAG: ${{ inputs.image-tag }}",
    "INPUT_REGISTRY: ${{ inputs.registry }}" }) do
    t:expect(action):contains(var)
  end
end)
