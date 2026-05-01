export RELEASE="0.0.7"
export BUCKETNAME="kivomotion-app-frontend-prod"

rm -rf ./build/web

flutter build web --release --base-href /$RELEASE/

mkdir -p ./build/web_output/$RELEASE
mv build/web/* ./build/web_output/$RELEASE/
mv build/web_output/$RELEASE/index.html build/web_output/index.html
cp build/web_output/$RELEASE/version.json ./build/web_output/version.json

aws s3 cp build/web_output/$RELEASE/ s3://$BUCKETNAME/$RELEASE/ \
    --recursive \
    --cache-control "public, max-age=31536000, immutable"

aws s3 cp build/web_output/index.html s3://$BUCKETNAME/ \
    --cache-control "no-store, no-cache, must-revalidate"

aws s3 cp build/web_output/version.json s3://$BUCKETNAME/ \
    --cache-control "public, no-cache, must-revalidate"