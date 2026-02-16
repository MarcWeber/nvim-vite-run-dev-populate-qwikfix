local M = {}

function M.launch_qwik_watcher(opts)
  local qwick_dev = opts.qwick_dev or "pnpm run dev"
  local pipe_path = "/tmp/qwik_qf_" .. os.time()
  vim.fn.system("mkfifo " .. pipe_path)

  local uv = vim.loop or vim.uv
  uv.fs_open(pipe_path, "r", 438, function(err, fd)
    if err or not fd then 
      return vim.schedule(function() print("Pipe Error: " .. (err or "no fd")) end)
    end
    
    local read_handle = uv.new_pipe(false)
    read_handle:open(fd)
    local current_bucket = ""

    read_handle:read_start(function(read_err, data)
      if read_err or not data then return end
      current_bucket = current_bucket .. data

      -- Trigger on "hmr update" which signals the end of a build/error cycle
      local pattern = "%d+:%d+:%d+ [AP]M %[vite%].*"
      if current_bucket:find(pattern) then
        -- Strip ANSI color codes
        local clean = current_bucket:gsub("\x1b%[[0-9;]*%m", "")
        local lines = vim.split(clean, "[\n\r]+")

        vim.g.lines = lines

        -- Filter for actual error content before sending to Quickfix
        if #lines > 1 then
          vim.schedule(function()
            -- Vite/Node error format: File path, line number, and message
            vim.cmd('Errorformat vite-node')
            vim.fn.setqflist({}, 'r', { title = "Qwik Watcher", lines = lines })
          end)
        end
        current_bucket = ""
      end
    end)
    _G._qwik_read_handle = read_handle
  end)

  -- Launch pnpm run dev and pipe both stdout and stderr
  local qwik_cmd = string.format(qwick_dev .. " |& tee %s", pipe_path)
  
  vim.cmd("split")
  vim.fn.termopen(qwik_cmd, {
    on_exit = function()
      if _G._qwik_read_handle then
        _G._qwik_read_handle:read_stop()
        _G._qwik_read_handle:close()
      end
      os.remove(pipe_path)
    end
  })
end

return M
