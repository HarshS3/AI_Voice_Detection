# Pre-Hackathon Checklist

Use this checklist to ensure everything is ready before your presentation!

## ✅ Configuration

- [ ] Update API endpoint in `lib/config/app_config.dart`
- [ ] Test API connection with sample audio file
- [ ] Verify API returns correct JSON format (`result`, `confidence`)
- [ ] Update application ID in `android/app/build.gradle.kts` (optional)

## ✅ Dependencies

- [ ] Run `flutter pub get` to install all packages
- [ ] Verify no dependency conflicts
- [ ] Check Flutter SDK version (3.10.8+)

## ✅ API Server

- [ ] ML model is loaded and working
- [ ] Server is accessible from mobile device
- [ ] `/analyze` endpoint accepts multipart/form-data
- [ ] API returns results within reasonable time (<5 seconds)
- [ ] Error handling is implemented
- [ ] Server logs requests for debugging

## ✅ Testing on Device

- [ ] App builds successfully (`flutter build apk`)
- [ ] App installs on Android device
- [ ] All permissions are requested and granted
- [ ] Manual recording works (test buttons)
- [ ] API connection successful (audio analyzed)
- [ ] Results display correctly with confidence
- [ ] UI is responsive and smooth

## ✅ Phone Call Testing

- [ ] App detects incoming calls
- [ ] App detects outgoing calls
- [ ] Recording starts automatically
- [ ] Analysis runs periodically (every 5 seconds)
- [ ] Results update in real-time
- [ ] Recording stops when call ends
- [ ] No crashes during calls

## ✅ UI/UX

- [ ] Status icon updates correctly
- [ ] Recording indicator appears during recording
- [ ] Confidence percentage displays properly
- [ ] Color coding works (green=Human, red=AI)
- [ ] Layout looks good on different screen sizes
- [ ] No overflow or layout issues

## ✅ Error Handling

- [ ] App handles permission denials gracefully
- [ ] Network errors show appropriate messages
- [ ] API errors are caught and displayed
- [ ] App doesn't crash on unexpected responses
- [ ] User-friendly error messages

## ✅ Performance

- [ ] App starts quickly
- [ ] Call detection is instant
- [ ] No lag during recording
- [ ] API response time is acceptable
- [ ] Battery usage is reasonable
- [ ] Memory usage is stable

## ✅ Demo Preparation

- [ ] Prepare test device with app installed
- [ ] Have backup phone to make test calls
- [ ] Prepare sample AI voice audio (for manual test)
- [ ] Prepare sample human voice audio (for manual test)
- [ ] Test complete demo flow at least once
- [ ] Have screenshots/recordings of app working
- [ ] Prepare elevator pitch (what problem it solves)

## ✅ Backup Plans

- [ ] Have APK file ready for quick reinstall
- [ ] Save screenshots of successful tests
- [ ] Record video of working demo
- [ ] Have manual test mode as backup
- [ ] Prepare explanation if API is unreachable
- [ ] Know your model's accuracy metrics

## ✅ Presentation

- [ ] Can explain the problem you're solving
- [ ] Can demonstrate live call detection
- [ ] Can show manual recording as fallback
- [ ] Understand how your ML model works
- [ ] Can explain the tech stack
- [ ] Have talking points about future improvements

## ✅ Documentation

- [ ] README.md is updated
- [ ] API endpoint is documented
- [ ] Setup instructions are clear
- [ ] Known limitations are listed

## 🔥 Pro Tips for Demo

1. **Test Both Modes**: Show automatic call detection AND manual recording
2. **Visual Appeal**: The confidence percentage and color coding are impressive
3. **Speed**: Emphasize real-time analysis (every 5 seconds)
4. **Backup**: Have a video recording if live demo fails
5. **Story**: Explain WHY this matters (fraud prevention, security, etc.)

## 📱 Day-of-Hackathon Checklist

**Morning:**
- [ ] Charge phone to 100%
- [ ] Verify API server is running
- [ ] Test app one final time
- [ ] Clear app data and test from scratch

**Before Presenting:**
- [ ] Close background apps
- [ ] Enable Do Not Disturb (except demo phone)
- [ ] Have API server running and verified
- [ ] App is open and ready
- [ ] Permissions are granted

**During Demo:**
- [ ] Start with manual test (safer)
- [ ] Show live call if confident
- [ ] Explain each step clearly
- [ ] Highlight the ML model accuracy
- [ ] Mention real-world applications

## 🎯 Talking Points

**Problem:**
"Deepfake audio is becoming more sophisticated. We need real-time detection to prevent fraud and scams over phone calls."

**Solution:**
"Our app analyzes voice in real-time during calls, using machine learning to detect AI-generated voices with [X]% accuracy."

**Impact:**
"This can protect users from:
- Phone scams using AI voices
- Deepfake fraud in customer service
- Identity theft via voice impersonation"

**Tech Highlights:**
- Real-time processing (5-second intervals)
- Offline-capable (with local model)
- User-friendly interface
- Privacy-focused (data processed via API)

## 🚀 After Hackathon

- [ ] Collect feedback from judges
- [ ] Note any bugs encountered
- [ ] Document improvement ideas
- [ ] Consider open-sourcing
- [ ] Add to portfolio

---

**Remember:** Even if something goes wrong during the demo, you can fall back to manual testing or video recording. Be confident and explain your approach clearly!

**Good luck! You've got this! 🎉**
