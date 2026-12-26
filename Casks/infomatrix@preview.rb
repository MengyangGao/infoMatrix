cask "infomatrix@preview" do
  version "0.3.0,2"
  sha256 "d38991001f8973b6eac8dfe33d0453fef67ed12fe5aea66d904967d4f448fc02"

  url "https://github.com/MengyangGao/infoMatrix/releases/download/preview-#{version.csv.first}-#{version.csv.second}/InfoMatrix-macos.zip"
  name "InfoMatrix"
  desc "Local RSS reader with bookmarks and notes"
  homepage "https://github.com/MengyangGao/infoMatrix"

  livecheck do
    url "https://github.com/MengyangGao/infoMatrix.git"
    regex(/^preview-(\d+\.\d+\.\d+)-(\d+)$/i)
    strategy :git do |tags, regex|
      tags.filter_map do |tag|
        match = tag.match(regex)
        next if match.blank?

        "#{match[1]},#{match[2]}"
      end
    end
  end

  conflicts_with cask: "infomatrix"
  depends_on macos: :sonoma

  app "InfoMatrix.app"

  caveats <<~EOS
    This preview is ad-hoc signed and has not been notarized by Apple.
    macOS may block launch. Keep a copy of your library before upgrading.
    Installation guide: https://github.com/MengyangGao/infoMatrix/blob/main/docs/downloads.md
  EOS
end
