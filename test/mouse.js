// 실제 마우스 이벤트를 화면 좌표에 보냄: osascript -l JavaScript test/mouse.js X Y [move]  (기본은 우클릭)
ObjC.import('CoreGraphics');
function run(argv) {
    var p = {x: parseFloat(argv[0]), y: parseFloat(argv[1])};
    if (argv[2] == 'move') { $.CGEventPost(0, $.CGEventCreateMouseEvent(null, 5, p, 0)); return; }
    $.CGEventPost(0, $.CGEventCreateMouseEvent(null, 3, p, 1));
    delay(0.1);
    $.CGEventPost(0, $.CGEventCreateMouseEvent(null, 4, p, 1));
}
