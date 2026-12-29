#!/bin/zsh
cd "${0:A:h}" || exit 1
/usr/bin/python3 renew.py status
echo '1  Open SlopeSense in Xcode'
echo '2  Build and install on paired phone (read README first)'
echo '3  Check renewal now'
echo '4  Enable scheduled checks'
echo '5  Disable scheduled checks'
echo '6  Show recent checks'
echo '7  Run offline tests'
read "choice?Choose an action or press Return to quit > "
case "$choice" in
1) open SlopeSense.xcodeproj ;;
2) /usr/bin/python3 renew.py install ;;
3) /usr/bin/python3 renew.py check ;;
4) /usr/bin/python3 renew.py enable ;;
5) /usr/bin/python3 renew.py disable ;;
6) tail -30 .local/check.log ;;
7) /usr/bin/python3 -B -m unittest -v ;;
esac
