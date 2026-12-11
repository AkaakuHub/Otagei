# Otagei

オタ芸の技と技連をWebで試写し、iPhoneのARで床に配置して再生します。技データとアバターはこのリポジトリに同梱しています。

## Web

リポジトリのルートを静的配信し、`index.html`を開きます。ローカル確認はルートで`python3 -m http.server 8000`を実行し、`http://localhost:8000`を開きます。技一覧から単技を試写し、技連の追加・削除・順序・BPMを編集できます。

## iPhone AR

Xcodeで`OtageiAR.xcodeproj`を開き、署名チームとARKit対応のiPhoneを選びます。iOS 17以降に対応する構成です。「ARを開始」を押し、画面中央を床に向けて「床に配置」を押してください。

WebとiPhoneの「技連」は各端末に保存されます。「書き出す」で作成したJSONは、どちらの「読み込む」でも使用できます。

## 技データ

WebとiPhoneは`Sources/OtageiMotion/Resources/techniques.json`を読みます。各技は一意の`id`、`name`、全体の拍数`beats`、0拍から始まる`keys`を持ちます。各姿勢は体の向き、左肩の前後・左右、左肘、右肩の前後・左右、右肘の順で、単位は度です。技連ファイルは整数の`bpm`と技IDの配列`techniques`を持ちます。

`OtageiARCore`はARKitのカメラ設定、水平な床の検出、カメラに正面を向けた配置姿勢、床のガイド表示を提供するSwift Packageです。アバターの読み込み、描画、振付の再生は各アプリが担当します。
