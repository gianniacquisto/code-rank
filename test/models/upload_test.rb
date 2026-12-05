require "test_helper"

class UploadTest < ActiveSupport::TestCase
  include UploadFiles

  setup { @user = users(:one) }

  test "stores a PNG, a WebP and an SVG under a year folder, typed by their content" do
    { PNG => [ "image/png", "png" ], WEBP => [ "image/webp", "webp" ], SVG => [ "image/svg+xml", "svg" ] }.each do |bytes, (type, extension)|
      upload = store(bytes, "diagram.exe")

      assert upload.persisted?, upload.errors.full_messages.to_sentence
      assert_equal @user, upload.user
      assert_equal type, upload.content_type
      assert_equal bytes.bytesize, upload.byte_size
      assert_match %r{\A#{Time.current.year}/[0-9a-f]{32}\.#{extension}\z}, upload.path
      assert_equal "/uploads/#{upload.path}", upload.url
      assert_equal bytes.b, upload.file.binread
    end
  end

  test "accepts the declaration, comments, a plain doctype, a byte order mark and fragment links drawing tools write" do
    document = "﻿" + <<~SVG
      <?xml version="1.0" encoding="UTF-8" standalone="no"?>
      <!-- Made with a drawing tool -->
      <!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" "http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd">
      #{svg('<defs><marker id="a"/></defs><style>.b { fill: red }</style><use href="#a"/><use xlink:href="#a"/><path style="fill: blue" marker-end="url(#a)"/>')}
    SVG

    upload = store(document, "drawing.svg")

    assert upload.persisted?, upload.errors.full_messages.to_sentence
  end

  test "refuses an SVG that could run script or reach elsewhere" do
    {
      "a script element" => svg("<script>alert(1)</script>"),
      "a script element under a prefix" => svg('<s:script xmlns:s="http://www.w3.org/2000/svg">alert(1)</s:script>'),
      "an uppercase script element" => svg("<SCRIPT>alert(1)</SCRIPT>"),
      "a foreignObject" => svg("<foreignObject><p>hi</p></foreignObject>"),
      "an event handler on the root" => svg("", 'onload="alert(1)"'),
      "an event handler on a child" => svg('<rect OnClick="alert(1)"/>'),
      "a javascript link" => svg('<a href="javascript:alert(1)"><rect/></a>'),
      "an xlink to another host" => svg('<image xlink:href="https://example.com/a.png"/>'),
      "a link under another prefix" => svg('<image xmlns:z="http://www.w3.org/1999/xlink" z:href="https://example.com/a.png"/>'),
      "a data link" => svg('<use href="data:image/svg+xml;base64,PHN2Zy8+#x"/>'),
      "a relative link" => svg('<a href="/session/new"><rect/></a>'),
      "an animation that writes a link" => svg('<a><animate attributeName="href" values="javascript:alert(1)"/></a>'),
      "a set that writes a handler" => svg('<set attributeName="onmouseover" to="alert(1)"/>'),
      "a set that writes a link under a non-ASCII prefix" => svg('<a href="#a"><set xmlns:é="http://www.w3.org/1999/xlink" attributeName="é:href" to="https://example.com/"/></a>'),
      "an animation that writes a link under a non-Latin prefix" => svg('<a href="#a"><animate xmlns:リンク="http://www.w3.org/1999/xlink" attributeName=" リンク:href " values="/technologies"/></a>'),
      "a base that moves fragment links" => svg('<use href="#a"/>', 'xml:base="https://example.com/x.svg"'),
      "an HTML element" => svg('<meta xmlns="http://www.w3.org/1999/xhtml" http-equiv="refresh" content="0;url=https://example.com"/>'),
      "an entity that smuggles markup" => %(<!DOCTYPE svg [<!ENTITY x "<script>alert(1)</script>">]>#{svg("&x;")}),
      "a default attribute from the DTD" => %(<!DOCTYPE svg [<!ATTLIST svg onload CDATA "alert(1)">]>#{svg}),
      "an entity expansion bomb" => %(<!DOCTYPE svg [<!ENTITY a "aaaaaaaaaa"><!ENTITY b "&a;&a;&a;&a;&a;&a;&a;&a;&a;&a;">]>#{svg("<text>&b;</text>")}),
      "a stylesheet instruction" => %(<?xml-stylesheet type="text/xsl" href="https://example.com/x.xsl"?>#{svg}),
      "a stylesheet instruction after the root" => %(#{svg}<?xml-stylesheet href="https://example.com/x.css"?>),
      "an instruction deep inside" => svg("<g><g><?php echo 1 ?></g></g>"),
      "a script after many siblings" => svg("<g><rect/></g>" * 100 + "<g><script/></g>"),
      "another declared encoding" => %(<?xml version="1.0" encoding="UTF-7"?>#{svg("+ADw-script+AD4-")}),
      "an undeclared prefix" => svg("<x:script>alert(1)</x:script>")
    }.each do |what, document|
      upload = store(document, "diagram.svg")

      assert_not upload.persisted?, "accepted an SVG with #{what}"
      assert_equal [ "SVG refused: it has to be plain UTF-8 without scripts, event handlers, foreignObject, HTML, a DTD subset or links outside the file." ],
        upload.errors.full_messages, what
    end
  end

  # Anyone signed in can send these: the check has to stay linear in the size of the file.
  test "checks an SVG packed with nodes quickly" do
    [ "<g/>", "<!---->", "<?a?>" ].each do |unit|
      document = svg(unit * ((2.megabytes - 200) / unit.bytesize))

      assert_nothing_raised { Timeout.timeout(10) { store(document, "packed.svg") } }
    end
  end

  test "refuses what is not a PNG, WebP or SVG, whatever its name says" do
    {
      "a GIF" => "GIF89a".b + "\0".b * 16,
      "a JPEG" => "\xFF\xD8\xFF\xE0".b + "\0".b * 16,
      "HTML" => "<!DOCTYPE html><html><body><script>alert(1)</script></body></html>",
      "XML with another root" => "<html><svg xmlns='http://www.w3.org/2000/svg'/></html>",
      "an svg root outside the SVG namespace" => "<svg><rect/></svg>",
      "broken XML" => "<svg xmlns='http://www.w3.org/2000/svg'><rect></svg>",
      "plain text" => "hello",
      "a RIFF that is not WebP" => "RIFF\x10\0\0\0WAVEfmt ".b,
      "a PNG signature cut short" => "\x89PNG".b,
      "a script in UTF-16, which the text checks could not read" => svg("<script>alert(1)</script>").encode("UTF-16"),
      "bytes that are not UTF-8" => "<svg xmlns='http://www.w3.org/2000/svg'>\xFF</svg>".b,
      "nesting past the parser's limit" => "<svg xmlns='http://www.w3.org/2000/svg'>#{"<g>" * 5000}#{"</g>" * 5000}</svg>"
    }.each do |what, bytes|
      upload = store(bytes, "diagram.png")

      assert_not upload.persisted?, "accepted #{what}"
      assert_equal [ "Only PNG, WebP and SVG images can be uploaded." ], upload.errors.full_messages, what
    end
  end

  test "refuses an empty file" do
    assert_equal [ "The file is empty." ], store("").errors.full_messages
  end

  test "takes a file of exactly 2 MB and refuses one byte more" do
    assert store(png_of(2.megabytes)).persisted?

    upload = store(png_of(2.megabytes + 1))

    assert_not upload.persisted?
    assert_equal [ "The file is larger than 2 MB." ], upload.errors.full_messages
  end

  test "holds each user to 50 MB in total" do
    @user.uploads.create!(path: "2026/earlier.png", content_type: "image/png", byte_size: 50.megabytes - PNG.bytesize)

    assert store(PNG).persisted?, "the last bytes of the quota should be usable"
    upload = store(PNG)

    assert_not upload.persisted?
    assert_equal [ "This file would take you past your 50 MB of uploads." ], upload.errors.full_messages
    assert Upload.store(user: users(:two), file: uploaded_file(PNG)).persisted?, "the quota is per user"
  end

  test "a refused upload writes no file" do
    # A folder of its own: other tests write to the shared one at the same time.
    shared = Upload.root
    Dir.mktmpdir do |directory|
      Rails.configuration.x.uploads_root = Pathname(directory)

      store("hello")
      @user.uploads.create!(path: "2026/earlier.png", content_type: "image/png", byte_size: 50.megabytes)
      store(PNG)

      assert_empty Dir.children(directory)
    ensure
      Rails.configuration.x.uploads_root = shared
    end
  end

  test "a user with uploads cannot be deleted, since the files would lose their owner" do
    store(PNG)

    assert_not @user.destroy
  end

  private
    def store(bytes, name = "diagram.png")
      Upload.store(user: @user, file: uploaded_file(bytes, name))
    end

    def png_of(size)
      PNG + "\0".b * (size - PNG.bytesize)
    end
end
