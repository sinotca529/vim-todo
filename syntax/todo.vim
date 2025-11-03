if exists('b:current_syntax') | finish | endif
let b:current_syntax = 'todo'

syntax match TodoTaskLine /^\s*-\s*\[\s*[ xX]\s*\].*$/
syntax match TodoCheckboxDone /\[\s*[xX]\s*\]/ contained containedin=TodoTaskLine
syntax match TodoCheckboxOpen /\[\s*\]/         contained containedin=TodoTaskLine
syntax match TodoTaskId /\<T\d\{5}\>/ containedin=TodoTaskLine
syntax match TodoTaskTitle /\<T\d\{5}\>\s\+\S\+\s\+\zs.*/ containedin=TodoTaskLine

syntax match TodoInboxHeading   /^##\s\+INBOX\s*$/
syntax match TodoDetailsHeading /^##\s\+DETAILS\s*$/
syntax match TodoHeadingId      /^###\s\+\zsT\d\{5}\ze\s*$/

syntax match TodoKVLine  /^\s*\w\+\s*:\s*.*/ contains=TodoKey,TodoSep,TodoValue
syntax match TodoKey     /^\s*\zs\w\+\ze\s*:/ contained containedin=TodoKVLine
syntax match TodoSep     /:/                   contained containedin=TodoKVLine
syntax match TodoValue   /:\s*\zs.*$/          contained containedin=TodoKVLine

highlight default link TodoTaskLine        Normal
highlight default link TodoCheckboxDone    Boolean
highlight default link TodoCheckboxOpen    NonText
highlight default link TodoTaskId          Comment
highlight default link TodoTaskTitle       Title
highlight default link TodoInboxHeading    Title
highlight default link TodoDetailsHeading  Statement
highlight default link TodoHeadingId       Identifier

highlight default link TodoKVLine          Normal
highlight default link TodoKey             Identifier
highlight default link TodoSep             Delimiter
highlight default link TodoValue           String
