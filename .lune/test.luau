--!strict

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local mounts = require("./Mounts")
local project = require("./Project")

type Line = { kind: string, message: string }
type Job = { id: string, place: string, label: string, harness: boolean, args: { string } }

local contexts = { Server = "server", Client = "client", Loopback = "loopback" }

-- extra ree flags for one harness
local harnessFlags: { [string]: { string } } = {
	["tests/Server/Jest.luau"] = { "--load-module" },
}

-- what the place's own scripts print once the server and client have booted and talked
local bootLines = { "Server services ready", "Client controllers ready", "Packet round trip" }

local jobsFile = "build/test/jobs.json"

local function isKnownGap(output: { Line }, index: number): boolean
	local message = output[index].message
	local nextLine = output[index + 1]
	if message == "Scribe SUBSYSTEM_HOOK_ERROR" then
		return nextLine ~= nil and string.find(nextLine.message, "HasRobloxSubscription", 1, true) ~= nil
	end
	return string.find(message, "conch-ui.src.components.ui.executor:257", 1, true) ~= nil
end

-- false when a line is a FAIL or an error the emulator does not explain
local function checkLines(output: { Line }): boolean
	local passed = true
	for index, line in output do
		if string.sub(line.message, 1, 5) == "FAIL " then
			passed = false
			print(`  {line.message}`)
		elseif line.kind == "error" and not isKnownGap(output, index) then
			passed = false
			print(`  error: {line.message}`)
		end
	end
	return passed
end

local function checkHarness(job: Job, output: { Line }, status: string?): boolean
	local passed = status == "ok" and checkLines(output)
	local done = false
	for _, line in output do
		done = done or line.message == "@done"
	end
	if not done then
		passed = false
		print(`  {job.label} did not reach @done (status {status})`)
	end
	return passed
end

-- The place's own Bootstrap scripts on a server and its client (no harness)
local function checkPlaceScripts(output: { Line }, status: string?): boolean
	local passed = status == "ok" and checkLines(output)
	for _, expected in bootLines do
		local seen = false
		for _, line in output do
			seen = seen or string.find(line.message, expected, 1, true) ~= nil
		end
		if not seen then
			passed = false
			print(`  never printed "{expected}"`)
		end
	end
	return passed
end

local function addJob(jobs: { Job }, place: string, label: string, harness: boolean, args: { string })
	table.insert(args, "--native")
	for _, arg in mounts(place) do
		table.insert(args, arg)
	end
	table.insert(
		jobs,
		{ id = `{place}:{label}`, place = place, label = label, harness = harness, args = args }
	)
end

if not fs.isDir("tests") then
	print("Run this from the project root: lune run test")
	process.exit(1)
end

project.Sync()

local jobs: { Job } = {}
for _, place in project.Places() do
	addJob(jobs, place, "place scripts (loopback)", false, { "--run-context", "loopback", "--seconds", "5" })
	for folder, context in contexts do
		local directory = `tests/{folder}`
		if fs.isDir(directory) then
			local names = fs.readDir(directory)
			table.sort(names)
			for _, name in names do
				if string.sub(name, -5) == ".luau" then
					local path = `{directory}/{name}`
					local args = { "--harness", path, "--run-context", context, "--seconds", "30" }
					for _, flag in harnessFlags[path] or {} do
						table.insert(args, flag)
					end
					addJob(jobs, place, path, true, args)
				end
			end
		end
	end
end

local spec = {}
for _, job in jobs do
	table.insert(spec, { id = job.id, args = job.args })
end
fs.writeDir("build/test")
fs.writeFile(jobsFile, serde.encode("json", { jobs = spec }))

local result = process.exec("ree", { "run", "--batch", jobsFile })
local reportLine = nil
for _, line in string.split(result.stdout, "\n") do
	if string.sub(line, 1, 1) == "{" then
		reportLine = line
	end
end
local ok, report = pcall(serde.decode, "json" :: "json", reportLine or "")
if not ok or type(report) ~= "table" or type(report.results) ~= "table" then
	print(`FAIL ree printed no batch report\n{result.stdout}{result.stderr}`)
	process.exit(1)
end

local results: { [string]: any } = {}
for _, entry in report.results do
	if type(entry) == "table" and entry.id then
		results[entry.id] = entry
	end
end

local failures = 0
for _, job in jobs do
	local entry = results[job.id]
	local summary = if entry and type(entry.summary) == "table" then entry.summary else nil
	local passed
	if not summary then
		passed = false
		print(`  ree ran no report: {if entry then entry.error or "no summary" else "missing result"}`)
	else
		local output = summary.output or {}
		passed = if job.harness
			then checkHarness(job, output, summary.status)
			else checkPlaceScripts(output, summary.status)
	end
	print(`{if passed then "PASS" else "FAIL"} {job.place} {job.label}`)
	if not passed then
		failures += 1
	end
end

if failures > 0 then
	print(`{failures} harness(es) failed`)
	process.exit(1)
end
print("All harnesses passed")
