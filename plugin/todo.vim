if exists('g:loaded_todo') | finish | endif
let g:loaded_todo = 1

" =============================================================================
"   Utility
" =============================================================================

function! s:find_heading_line(level, name) abort
  let hashes = repeat('#', a:level)
  let pat = '^' . hashes . '\s*' . escape(a:name, '\') . '\s*$'
  let lines = getbufline(bufnr('%'), 1, '$')
  for i in range(0, len(lines)-1)
    if lines[i] =~? pat
      return i + 1
    endif
  endfor
  return 0
endfunction

" 見出しブロックの範囲を返す（開始行〜次の見出し直前）
" 戻り値: {'ok':1, 'start':N, 'end':M}  or {'ok':0}
function! s:heading_block_range(level, name) abort
  " 1) 開始行（### name など）を見つける
  let start = s:find_heading_line(a:level, a:name)
  if start == 0
    return {'ok': 0}
  endif

  " 2) 次の「レベル以上」の見出しで終端（同レベル or 上位レベル）
  let lines = getbufline(bufnr('%'), 1, '$')
  let end = len(lines)
  for l in range(start + 1, end)
    if lines[l - 1] =~# '^#\+'
      " 先頭の # の数を数える
      let h = matchstr(lines[l - 1], '^#\+')
      if strlen(h) <= a:level
        let end = l - 1
        break
      endif
    endif
  endfor

  return {'ok': 1, 'start': start, 'end': end}
endfunction

" DETAILS ブロック (### {task_id}) のヘッダに key:value を設定する
" 既存キーは上書き、無ければ追記。空文字なら 'key:' を残す。
function! s:detail_set(task_id, key, value) abort
  let block = s:heading_block_range(3, a:task_id)
  if !block.ok
    echom '[todo] DETAILS block not found: ' . a:task_id
    return 0
  endif

  let heading_line = block.start
  let block_end    = block.end

  let header_start = 0
  let header_end   = 0

  let line_num = heading_line + 1
  while line_num <= block_end
    let text = getline(line_num)
    let is_blank_line   = (text =~# '^\s*$')
    let is_kv_line      = (text =~# '^\w\+:\s*')
    let is_non_kv_line  = (!is_kv_line && !is_blank_line)

    if is_blank_line || is_non_kv_line | break | endif

    if header_start == 0
      let header_start = line_num
    endif
    let header_end = line_num
    let line_num += 1
  endwhile

  let formatted_line = empty(a:value) ? (a:key . ':') : (a:key . ': ' . a:value)

  if header_start > 0
    " 既存キーの上書きまたは追記
    for current in range(header_start, header_end)
      let line_text = getline(current)
      let matches_key = (line_text =~# '^' . escape(a:key, '\') . ':\s*')
      if matches_key
        call setline(current, formatted_line)
        return 1
      endif
    endfor
    call append(header_end, formatted_line)
    return 1
  endif

  " ヘッダが存在しない場合
  call append(heading_line, formatted_line)
  let next_line = getline(heading_line + 1)
  let has_blank_after = (next_line =~# '^\s*$')
  if !has_blank_after
    call append(heading_line + 1, '')
  endif
  return 1
endfunction

function! todo#next_id() abort
  let lines = getbufline(bufnr('%'), 1, '$')
  let maxn = 0
  for s in lines
    let idx = 0
    while 1
      let m = matchstr(s, 'T\zs\d\{5}', idx)
      if empty(m) | break | endif
      let n = str2nr(m)
      if n > maxn | let maxn = n | endif
      let idx = matchend(s, 'T\d\{5}', idx)
    endwhile
  endfor
  return printf('T%05d', maxn + 1)
endfunction

function! s:append_detail_entry(id, due, title) abort
  " 1) DETAILS の位置を取得。無ければ末尾に作る
  let details_lnum = s:find_heading_line(2, 'DETAILS')
  if details_lnum == 0
    let last = line('$')
    " 末尾が空行でなければ空行を足す
    if getline(last) !~# '^\s*$'
      call append(last, '')
      let last += 1
    endif
    call append(last, '## DETAILS')
    call append(last + 1, '')
    let details_lnum = last + 1
  endif

  " 2) DETAILS セクションの終端を見つける（次の "## " まで／なければ末尾）
  let lines = getbufline(bufnr('%'), 1, '$')
  let end_lnum = len(lines)
  for i in range(details_lnum, len(lines))
    if lines[i - 1] =~? '^##\s\+' && i != details_lnum
      let end_lnum = i - 1
      break
    endif
  endfor

  " 3) 重複チェック：### TNNNNN が既に存在するなら何もしない
  let idpat = '^###\s\+' . escape(a:id, '\') . '\s*$'
  for i in range(details_lnum + 1, end_lnum)
    if getbufline(bufnr('%'), i, i)[0] =~# idpat
      echom '[todo] DETAILS: 既に存在するため追記をスキップ: ' . a:id
      return
    endif
  endfor

  " 4) 追記位置（DETAILS セクション末尾）。直前が空でなければ空行を入れる
  let insert_at = end_lnum
  if getline(insert_at) !~# '^\s*$'
    call append(insert_at, '')
    let insert_at += 1
  endif

  " 5) ブロックを追加
  call append(insert_at, '### ' . a:id)
  call append(insert_at + 1, 'title: ' . a:title)
  call append(insert_at + 2, 'due: ' . a:due)
  call append(insert_at + 3, '')  " 見やすさのため空行
endfunction

function! s:details_parse() abort
  let section = s:heading_block_range(2, 'DETAILS')
  if !section.ok
    return {'items': {}, 'errors': []}
  endif

  let items = {}
  let errors = []
  let lnum = section.start + 1

  while lnum <= section.end
    let line = getline(lnum)
    if line =~# '^\s*###\s\+\S'
      let raw_id = matchstr(line, '^\s*###\s\+\zs.*\S')
      let task_id = trim(raw_id)
      let id_lnum = lnum

      if task_id !~# '^T\d\{5}$'
        call add(errors, {'severity':'fatal','id':'','reason':'invalid id','lnum': id_lnum})
        let lnum += 1
        continue
      endif
      if has_key(items, task_id)
        call add(errors, {'severity':'fatal','id': task_id,'reason':'duplicate id','lnum': id_lnum})
        let lnum += 1
        continue
      endif

      let block = s:heading_block_range(3, task_id)
      if !block.ok
        call add(errors, {'severity':'fatal','id': task_id,'reason':'block not found','lnum': id_lnum})
        let lnum += 1
        continue
      endif

      let kvs = {}
      for i in range(block.start + 1, block.end)
        let s = getline(i)
        let p = match(s, ':')
        if p < 0
          continue
        endif
        let key = trim(strpart(s, 0, p))
        let val = trim(strpart(s, p + 1))
        if !empty(key) && !has_key(kvs, key)
          let kvs[key] = val
        endif
      endfor

      let items[task_id] = kvs
      let lnum = block.end + 1
      continue
    endif
    let lnum += 1
  endwhile

  return {'items': items, 'errors': errors}
endfunction

" =============================================================================
"   Commands
" =============================================================================

command! -nargs=0 TodoNew call todo#new_task()
function! todo#new_task() abort
  let title = input('Title: ')
  if empty(title)
    echohl ErrorMsg | echom '[todo] タイトルが空です' | echohl None
    return
  endif

  let raw_due = input('Due (YYYY-MM-DD, empty for none): ')
  if !empty(raw_due) && raw_due !~# '^\d\{4}-\d\{2}-\d\{2}$'
    echohl ErrorMsg | echom '[todo] due は YYYY-MM-DD 形式で指定してください（空可）' | echohl None
    return
  endif
  let due = empty(raw_due) ? '' : raw_due

  let new_id = todo#next_id()
  let due_field = empty(due) ? '----------' : due
  let list_line = printf('- [ ] %s %s %s', new_id, due_field, title)

  let insert_lnum = line('.') + 1
  let inbox_lnum = s:find_heading_line(2, 'INBOX')
  if inbox_lnum > 0
    let insert_lnum = inbox_lnum + 1
    if getline(insert_lnum) !~# '^\s*$'
      call append(inbox_lnum, '')
      let insert_lnum = inbox_lnum + 2
    endif
  endif

  call append(insert_lnum - 1, list_line)
  call cursor(insert_lnum, 1)

  call s:append_detail_entry(new_id, due, title)
  echom printf('[todo] 新規: %s %s', new_id, due_field)
endfunction

command! TodoToggle call todo#task_toggle()
function! todo#task_toggle() abort
  let line_text = getline('.')
  let is_task_line = (line_text =~# '^\s*-\s*\[\s*[ xX]\s*\]\s\+T\d\{5}\>')
  if !is_task_line
    echom '[todo] not a task line'
    return
  endif

  let task_id = matchstr(line_text, '\<T\d\{5}\>')
  let parsed = s:details_parse()

  if !has_key(parsed.items, task_id)
    echom '[todo] DETAILS not found for ' . task_id
    return
  endif

  let kvs = parsed.items[task_id]
  let current_done = get(kvs, 'done', '')
  let new_done = empty(current_done) ? strftime('%Y-%m-%d') : ''

  call s:detail_set(task_id, 'done', new_done)
  call todo#sync()
endfunction

command! -nargs=0 TodoSync call todo#sync()
function! todo#sync() abort
  let _view = winsaveview()
  try
    let result = s:details_parse()

    let warn_cnt = len(filter(copy(result.errors), 'v:val.severity ==# "warn"'))
    let fatal_cnt = len(filter(copy(result.errors), 'v:val.severity ==# "fatal"'))
    for e in result.errors
      let sev = e.severity
      let id = get(e, 'id', '')
      let lnum = get(e, 'lnum', 0)
      let reason = e.reason
      echom printf('[todo][%s] %s %s (ln=%d)', sev, empty(id) ? '-' : id, reason, lnum)
    endfor

    if fatal_cnt > 0
      echom printf('[todo] synced: 0 (fatal=%d warn=%d)', fatal_cnt, warn_cnt)
      return 0
    endif

    let details_range = s:heading_block_range(2, 'DETAILS')
    let has_details = details_range.ok

    let updated = 0
    for lnum in range(1, line('$'))
      if has_details && lnum >= details_range.start && lnum <= details_range.end
        continue
      endif

      let text = getline(lnum)
      if text =~# '^\s*-\s*\[\s*[ xX]\s*\]\s\+T\d\{5}\>'
        let id = matchstr(text, '\<T\d\{5}\>')
        if has_key(result.items, id)
          let kvs = result.items[id]
          let checkbox = empty(get(kvs, 'done', '')) ? '[ ]' : '[x]'
          let due_val = get(kvs, 'due', '')
          let due = empty(due_val) ? '----------' : due_val
          let title = get(kvs, 'title', '')
          let new_line = printf('- %s %s %s %s', checkbox, id, due, title)
          if new_line !=# text
            call setline(lnum, new_line)
            let updated += 1
          endif
        endif
      endif
    endfor

    echom printf('[todo] synced: %d (fatal=%d warn=%d)', updated, fatal_cnt, warn_cnt)
    return updated
  finally
    call winrestview(_view)
  endtry
endfunction

command! -nargs=0 TodoLint call todo#lint()
function! todo#lint() abort
  let parsed = s:details_parse()
  let errors = copy(parsed.errors)

  for id in keys(parsed.items)
    let kv = parsed.items[id]
    let lnum = s:find_heading_line(3, id)

    if !has_key(kv, 'title') || empty(get(kv, 'title', ''))
      call add(errors, {'severity':'fatal','id': id,'reason':'title missing','lnum': lnum})
    endif

    if has_key(kv, 'due')
      let v = get(kv, 'due', '')
      if !empty(v) && v !~# '^\d\{4}-\d\{2}-\d\{2}$'
        call add(errors, {'severity':'fatal','id': id,'reason':'invalid due','lnum': lnum})
      endif
    endif

    if has_key(kv, 'done')
      let v = get(kv, 'done', '')
      if !empty(v) && v !~# '^\d\{4}-\d\{2}-\d\{2}$'
        call add(errors, {'severity':'warn','id': id,'reason':'invalid done','lnum': lnum})
      endif
    endif
  endfor

  let warn_cnt = len(filter(copy(errors), 'v:val.severity ==# "warn"'))
  let fatal_cnt = len(filter(copy(errors), 'v:val.severity ==# "fatal"'))

  if empty(errors)
    echom '[todo][lint] ok'
    return
  endif

  for e in errors
    echom printf('[todo][lint][%s] %s %s (ln=%d)',
          \ e.severity,
          \ empty(get(e, 'id', '')) ? '-' : e.id,
          \ e.reason,
          \ get(e, 'lnum', 0))
  endfor
  echom printf('[todo][lint] fatal=%d warn=%d', fatal_cnt, warn_cnt)
endfunction

command! -nargs=0 TodoGotoDetails call todo#details_goto()
function! todo#details_goto() abort
  let line = getline('.')
  let id = matchstr(line, '\<T\d\{5}\>')
  if empty(id)
    let id = matchstr(line, '^\s*###\s\+\zsT\d\{5}\ze\s*$')
  endif
  if empty(id)
    echom '[todo] task id not found on this line'
    return
  endif

  let lnum = s:find_heading_line(3, id)
  if lnum == 0
    echom '[todo] DETAILS block not found: ' . id
    return
  endif

  call cursor(lnum, 1)
endfunction

" =============================================================================
"   Hook
" =============================================================================

augroup todo_autosync
  autocmd!
  autocmd BufWritePre * call todo#sync()
augroup END

" =============================================================================
"   Debug
" =============================================================================

command! -nargs=0 TodoDebugDetails call todo#debug_details()
function! todo#debug_details() abort
  let r = s:details_parse()
  let ids = sort(keys(r.items))
  let due_placeholder = get(g:, 'todo_due_placeholder', '----------')

  for id in ids
    let it = r.items[id]
    let due = empty(it.due) ? due_placeholder : it.due
    echom printf('[todo] %s | due=%s | title=%s', id, due, it.title)
  endfor

  for e in r.errors
    let sev = e.severity
    let id = get(e, 'id', '')
    let lnum = get(e, 'lnum', 0)
    let reason = e.reason
    echom printf('[todo][%s] %s %s (lnum=%d)', sev, empty(id) ? '-' : id, reason, lnum)
  endfor

  echom printf('[todo] entries=%d warnings=%d errors=%d',
        \ len(ids),
        \ len(filter(copy(r.errors), 'v:val.severity ==# "warn"')),
        \ len(filter(copy(r.errors), 'v:val.severity ==# "fatal"')))
endfunction
