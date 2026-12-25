-- Uncaught errors in callbacks and worker functions must not get lost. The code
-- runs in a process of its own, because luv ends the process after such an
-- error. The results are checked outside of the callbacks: an assert inside of
-- them would not be noticed if luv lost the error.
local function run_child(uv, code)
  local stderr = uv.new_pipe(false)
  local output = {}
  local exit_code

  local handle
  handle = assert(uv.spawn(uv.exepath(), {
    args = {"-e", "package.cpath = [[" .. package.cpath .. "]] " .. code},
    stdio = {nil, nil, stderr},
  }, function (status)
    exit_code = status
    uv.close(handle)
  end))

  uv.read_start(stderr, function (err, chunk)
    if chunk then
      output[#output + 1] = chunk
    else
      output[#output + 1] = err
      uv.close(stderr)
    end
  end)

  uv.run()
  return exit_code, table.concat(output)
end

return require('lib/tap')(function (test)

  test("error in a callback ends the process with a message", function (_, _, _, uv)
    local code, output = run_child(uv, [[
      local uv = require('luv')
      local timer = uv.new_timer()
      timer:start(1, 0, function () error('lost in callback') end)
      uv.run()
      os.exit(0)
    ]])
    assert(code ~= 0, "exit code is 0")
    assert(output:find("Uncaught Error: .*lost in callback"), output)
  end)

  test("error in a worker function is not a result", function (_, _, _, uv)
    local code, output = run_child(uv, [[
      local uv = require('luv')
      local work = uv.new_work(
        function () error('lost in worker') end,
        function (...) os.exit(select('#', ...) == 0 and 7 or 8) end)
      work:queue()
      uv.run()
    ]])
    assert(code == 7, "exit code is " .. tostring(code))
    assert(output:find("Uncaught Error: .*lost in worker"), output)
  end)

end)
