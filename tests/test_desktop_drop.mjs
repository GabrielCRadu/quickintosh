import test from 'node:test'
import assert from 'node:assert/strict'
import {library} from './library.mjs'

const {parse} = library('ui/desktop/DesktopDrop.js')
function drop(urls, text = '', mime = {}) {
    return parse({urls, hasUrls: !!urls.length, text, hasText: !!text, formats: Object.keys(mime),
        getDataAsString: key => mime[key],
        getDataAsArrayBuffer: key => Uint8Array.from(Buffer.from(mime[key], 'utf16le')).buffer})
}

test('Chromium URL takes precedence over selected text', () => {
    const url = 'https://example.org/path?one=1&two=2#ref'
    assert.equal(drop([url], 'title').values[0], url)
    assert.equal(drop([], url).kind, 'web-shortcut')
    assert.equal(drop([], 'arbitrary text'), null)
    assert.equal(drop(['javascript:alert(1)']), null)
    assert.equal(drop([url,'file:///tmp/file']), null)
})

test('Mozilla bookmark retains Unicode title', () => {
    const item = drop([], '', {'text/x-moz-url': 'https://example.org/\r\nPágina inicial'})
    assert.equal(item.name, 'Página inicial')
    assert.equal(item.values[0], 'https://example.org/')
})

test('native app ID and local file groups use separate operations', () => {
    assert.equal(drop([], '', {'application/x-quickintosh-app':'org.example.Editor'}).kind, 'app-shortcut')
    const urls = ['file:///tmp/Folder', 'file:///tmp/a%20b.txt']
    const files = drop(urls)
    assert.equal(files.kind, 'transfer')
    assert.deepEqual([...files.values], urls)
})
