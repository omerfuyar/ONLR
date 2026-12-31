-- What the source of a user's package on the web offers (DESIGN 11.2, 13.11): which addresses it may come from, and the version, the
-- archive and its checksum, from the package's remote manifest and from the latest release of a repository on GitHub. It asks for
-- nothing itself and knows no project: projectpackages.lua makes the requests.

---@class onlr.editor.Offer
---@field version string
---@field archive string? the address of a .zip or .tar.gz
---@field sha256 string? the archive's SHA-256, in hexadecimal digits
---@field inside string? the folder of the archive that holds the package
---@field page string? where a browser shows it

local source = {}

---Whether a text is an address of the web.
---@param url any
---@return boolean
function source.isAddress(url)
  return type(url) == "string" and url:match("^https?://[^/]") ~= nil
end

---Why code may not come from an address, or nil when it may: over http:// anyone between the user and the server can change it, and its
---checksum with it. This computer's own server is as safe as its files.
---@param url string
---@return string?
function source.refused(url)
  local host = url:match("^http://([^/]+)")
  host = host and host:gsub("^.*@", ""):gsub(":%d+$", "")
  if host and host ~= "127.0.0.1" and host ~= "localhost" and host ~= "[::1]" then
    return ("%s is not a safe address: a package comes over https://, so that no one can change it on its way."):format(url)
  end
end

-- An address that a manifest names, whole or from where the manifest is.
local function resolved(base, ref)
  if type(ref) ~= "string" or ref == "" then
    return nil
  elseif source.isAddress(ref) then
    return ref
  end
  local origin = base:match("^(https?://[^/]+)")
  if not origin then
    return nil
  elseif ref:sub(1, 1) == "/" then
    return origin .. ref
  end
  return (base:match("^(https?://.*/)") or (origin .. "/")) .. ref
end

---The owner and the name of a repository on GitHub, or nil for another address.
---@param url string
---@return string? owner, string? repo
function source.github(url)
  local owner, repo = url:match("^https?://github%.com/([%w%-%._]+)/([%w%-%._]+)/?$")
  if owner then
    return owner, (repo:gsub("%.git$", ""))
  end
end

local function textOf(value)
  return type(value) == "string" and value ~= "" and value or nil
end

---What a remote manifest offers.
---@param data any the manifest, read as data
---@param url string where it came from
---@return onlr.editor.Offer? offer
---@return string? err
function source.ofManifest(data, url)
  if type(data) ~= "table" then
    return nil, "remote manifest is not a valid package manifest"
  elseif not textOf(data.version) then
    return nil, "remote manifest names no version"
  end
  return { version = data.version, archive = resolved(url, data.archive), sha256 = textOf(data.sha256), inside = textOf(data.inside) }
end

---What the latest release of a repository offers, or nil when it is none: the archive that is attached to it, else the one of its files that
---GitHub makes. Its tag is its version, whatever the manifest at the branch's head says, which may be of a version that is not released
---yet; and so a checksum of the manifest's is this archive's only when both name one version.
---@param release any GitHub's answer, read
---@param manifest onlr.editor.Offer? what the manifest at the branch's head offers
---@return onlr.editor.Offer?
function source.ofRelease(release, manifest)
  local tag = type(release) == "table" and textOf(release.tag_name)
  if not tag then
    return nil
  end
  local version = tag:gsub("^[vV]", "")
  local archive
  for _, asset in ipairs(type(release.assets) == "table" and release.assets or {}) do
    local url = type(asset) == "table" and textOf(asset.browser_download_url)
    if url and (url:match("%.zip$") or url:match("%.tar%.gz$") or url:match("%.tgz$")) then
      archive = url
      break
    end
  end
  return {
    version = version,
    archive = archive or textOf(release.zipball_url),
    sha256 = archive and manifest and manifest.version == version and manifest.sha256 or nil,
    inside = archive and manifest and manifest.inside or nil,
    page = textOf(release.html_url),
  }
end

---What the editor says once a package is replaced by what its source offered. An archive whose manifest.lua names another version than the
---offer is its author's mistake, and Check for updates goes on offering it, so the user is told why.
---@param name string
---@param version any the version that the archive's manifest.lua names
---@param offer { version: string?, archive: string }
---@return string text
---@return boolean? wrong whether the versions differ
function source.updated(name, version, offer)
  version = textOf(version)
  local text = ("Updated %s%s from %s in packages/%s/."):format(name, version and " " .. version or "", offer.archive, name)
  if version == offer.version then
    return text
  end
  return ("%s Its manifest.lua names %s, not the version %s that its source offers, so the update is offered again until its author corrects that."):format(
    text, version and "the version " .. version or "no version", tostring(offer.version)), true
end

return source
