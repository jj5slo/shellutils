#!/bin/bash

# 拡張グロブ（extglob）を有効化（数字のマッチングに使用）
shopt -s extglob

# ----------------------------------------
# 1つのPDFファイルを処理する関数
# ----------------------------------------
process_pdf() {
	local pdf_file="$1"
	local auto_mode="$2"

	# 拡張子チェック
	if [[ ! "$pdf_file" == *.[pP][dD][fF] ]]; then
		echo "Skip: $pdf_file (Not a PDF file)"
		return
	fi

	# PDFの存在するディレクトリパスとファイル名を取得
	local dirpath=$(dirname "$pdf_file")
	local filename=$(basename "$pdf_file")
	filename="${filename%.*}"

	# 出力プレフィックス（ディレクトリ + ファイル名）
	local output_prefix="${dirpath}/${filename}"

	# 自動モードの場合は更新日時を比較
	if [ "$auto_mode" -eq 1 ]; then
		local pages
		pages=$(LC_ALL=C pdfinfo "$pdf_file" |
			awk '/^Pages:/ {print $2}')
	
		if [[ "$pages" =~ ^[1-9][0-9]*$ ]]; then
			local up_to_date=1
			local png
			local i
	
			for ((i=1; i<=pages; i++)); do
				if [ "$pages" -eq 1 ]; then
					png="${output_prefix}.png"
				else
					png="${output_prefix}_(${i}).png"
				fi
	
				if [[ ! -f "$png" || ! -s "$png" ||
					  "$pdf_file" -nt "$png" ]]; then
					up_to_date=0
					break
				fi
			done
	
			if [ "$up_to_date" -eq 1 ]; then
				echo "Skip: $pdf_file (PNG is already up-to-date)"
				return
			fi
		fi
	fi
	echo "Processing: $pdf_file"

	# 変換前に古い画像（単一用 .png / 複数用 _(数字).png / 一時変換用 _数字.png）をクリア
	rm -f "${output_prefix}.png" "${output_prefix}_("+([0-9])").png" "${output_prefix}_"+([0-9]).png

	# PDFを一旦 _数字.png に変換 (300dpi)
	pdftoppm "$pdf_file" -r 300 -png -sep "_" "$output_prefix"

	# 今回生成された一時PNG（_数字.png）一覧を取得
	shopt -s nullglob
	local generated_pngs=("${output_prefix}_"+([0-9]).png)
	shopt -u nullglob

	# 枚数に応じたリネーム処理
	if [ ${#generated_pngs[@]} -eq 1 ]; then
		# 1ページのみ：サフィックスなしの ファイル名.png にリネーム
		mv -f "${generated_pngs[0]}" "${output_prefix}.png"
	elif [ ${#generated_pngs[@]} -gt 1 ]; then
		# 複数ページ：ファイル名_(1).png, ファイル名_(2).png ... にリネーム
		for f in "${generated_pngs[@]}"; do
			local num="${f#"${output_prefix}_"}"
			num="${num%.png}"
			# 先頭のゼロを除去（例: 01 -> 1）
			num=$((10#$num))
			mv -f "$f" "${output_prefix}_(${num}).png"
		done
	fi
}

# ----------------------------------------
# 引数なし（何も指定されなかった）場合の処理
# ----------------------------------------
if [ $# -eq 0 ]; then
	shopt -s nullglob
	pdf_files=(*.[pP][dD][fF])
	shopt -u nullglob

	# PDFファイルが存在しない場合
	if [ ${#pdf_files[@]} -eq 0 ]; then
		echo "No PDF files found in the current directory."
		exit 1
	fi

	echo "Auto-detecting all PDF files..."
	for pdf in "${pdf_files[@]}"; do
		process_pdf "$pdf" 1  # AUTO_MODE=1 として実行
	done

	echo "Done!"
	exit 0
fi

# ----------------------------------------
# 引数がある場合の処理（ディレクトリ、または個別ファイル）
# ----------------------------------------
for arg in "$@"; do
	# 1. 引数がディレクトリの場合
	if [ -d "$arg" ]; then
		shopt -s nullglob
		# 指定ディレクトリ直下のPDFを取得
		dir_pdfs=("$arg"/*.[pP][dD][fF])
		shopt -u nullglob

		if [ ${#dir_pdfs[@]} -eq 0 ]; then
			echo "No PDF files found in directory: $arg"
			continue
		fi

		echo "Directory detected: $arg (Found ${#dir_pdfs[@]} PDF files)"
		for pdf in "${dir_pdfs[@]}"; do
			# ディレクトリの一括処理は自動モード扱い（スキップ判定を有効に）する
			process_pdf "$pdf" 1
		done

	# 2. 引数がファイルの場合
	elif [ -f "$arg" ]; then
		# 個別にファイル指定された場合は強制上書き（AUTO_MODE=0）として処理する
		process_pdf "$arg" 0

	# 3. 存在しない、または無効なパスの場合
	else
		echo "Skip: $arg (Not found or not a valid file/directory)"
	fi
done

echo "Done!"

