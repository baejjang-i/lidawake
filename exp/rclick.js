// 실제 마우스 우클릭 이벤트를 좌표에 보냄: osascript -l JavaScript exp/rclick.js X Y
ObjC.import('CoreGraphics');
function run(argv) {
    var p = {x: parseFloat(argv[0]), y: parseFloat(argv[1])};
    $.CGEventPost(0, $.CGEventCreateMouseEvent(null, 3, p, 1));
    delay(0.1);
    $.CGEventPost(0, $.CGEventCreateMouseEvent(null, 4, p, 1));
}
