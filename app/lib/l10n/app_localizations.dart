import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// Product name, shown in the window title and app bar.
  ///
  /// In en, this message translates to:
  /// **'IPMAPP'**
  String get appTitle;

  /// No description provided for @errorNotAuthorized.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have permission to do that.'**
  String get errorNotAuthorized;

  /// No description provided for @errorFirmReadOnly.
  ///
  /// In en, this message translates to:
  /// **'This workspace is read-only. Renew your plan to make changes.'**
  String get errorFirmReadOnly;

  /// No description provided for @errorCoreSeatLimitReached.
  ///
  /// In en, this message translates to:
  /// **'Your plan\'s core-user limit is reached. Add a seat or upgrade.'**
  String get errorCoreSeatLimitReached;

  /// No description provided for @errorLastAdmin.
  ///
  /// In en, this message translates to:
  /// **'A firm needs at least one admin.'**
  String get errorLastAdmin;

  /// No description provided for @errorInvalidGstin.
  ///
  /// In en, this message translates to:
  /// **'That GSTIN is not valid. Check the 15 characters.'**
  String get errorInvalidGstin;

  /// No description provided for @errorInvalidPhone.
  ///
  /// In en, this message translates to:
  /// **'Enter a 10-digit Indian mobile number.'**
  String get errorInvalidPhone;

  /// No description provided for @errorInvalidInput.
  ///
  /// In en, this message translates to:
  /// **'Some details are missing or not valid.'**
  String get errorInvalidInput;

  /// No description provided for @errorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No connection. Check your internet and try again.'**
  String get errorNetwork;

  /// No description provided for @errorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get errorUnknown;

  /// No description provided for @errorProjectLimitReached.
  ///
  /// In en, this message translates to:
  /// **'Your plan\'s active-project limit is reached. Finish or archive a project, or upgrade.'**
  String get errorProjectLimitReached;

  /// No description provided for @errorDependencyCycle.
  ///
  /// In en, this message translates to:
  /// **'That would make activities wait on each other in a loop.'**
  String get errorDependencyCycle;

  /// No description provided for @errorOpenSnags.
  ///
  /// In en, this message translates to:
  /// **'Close every open snag before finishing Snag Rectification.'**
  String get errorOpenSnags;

  /// No description provided for @errorInvalidDates.
  ///
  /// In en, this message translates to:
  /// **'Check the dates: the end can\'t be before the start.'**
  String get errorInvalidDates;

  /// No description provided for @errorInsufficientStock.
  ///
  /// In en, this message translates to:
  /// **'Not enough stock there for that.'**
  String get errorInsufficientStock;

  /// No description provided for @errorInsufficientStockAt.
  ///
  /// In en, this message translates to:
  /// **'Not enough stock at {location} for that.'**
  String errorInsufficientStockAt(String location);

  /// No description provided for @errorInvalidState.
  ///
  /// In en, this message translates to:
  /// **'This request has moved on. Refresh and try again.'**
  String get errorInvalidState;

  /// No description provided for @errorFileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Files must be 20 MB or smaller.'**
  String get errorFileTooLarge;

  /// No description provided for @errorRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get errorRequired;

  /// No description provided for @errorInvalidEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get errorInvalidEmail;

  /// No description provided for @errorNameLength.
  ///
  /// In en, this message translates to:
  /// **'Use 2 to 120 characters.'**
  String get errorNameLength;

  /// No description provided for @errorPasswordShort.
  ///
  /// In en, this message translates to:
  /// **'Use at least 8 characters.'**
  String get errorPasswordShort;

  /// No description provided for @errorPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords don\'t match.'**
  String get errorPasswordMismatch;

  /// No description provided for @signInTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInTitle;

  /// No description provided for @signUpTitle.
  ///
  /// In en, this message translates to:
  /// **'Create your firm\'s account'**
  String get signUpTitle;

  /// No description provided for @signUpTrialNote.
  ///
  /// In en, this message translates to:
  /// **'14-day free trial. No card needed.'**
  String get signUpTrialNote;

  /// No description provided for @tabEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get tabEmail;

  /// No description provided for @tabMobileOtp.
  ///
  /// In en, this message translates to:
  /// **'Mobile OTP'**
  String get tabMobileOtp;

  /// No description provided for @orDivider.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get orDivider;

  /// No description provided for @fieldEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get fieldEmail;

  /// No description provided for @fieldPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get fieldPassword;

  /// No description provided for @fieldConfirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get fieldConfirmPassword;

  /// No description provided for @fieldFullName.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get fieldFullName;

  /// No description provided for @fieldFirmName.
  ///
  /// In en, this message translates to:
  /// **'Firm name'**
  String get fieldFirmName;

  /// No description provided for @fieldMobile.
  ///
  /// In en, this message translates to:
  /// **'Mobile number'**
  String get fieldMobile;

  /// No description provided for @fieldGstinOptional.
  ///
  /// In en, this message translates to:
  /// **'GSTIN (optional)'**
  String get fieldGstinOptional;

  /// No description provided for @actionSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get actionSignIn;

  /// No description provided for @actionSendCode.
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get actionSendCode;

  /// No description provided for @actionVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get actionVerify;

  /// No description provided for @actionResendCode.
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get actionResendCode;

  /// No description provided for @actionContinueWithGoogle.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get actionContinueWithGoogle;

  /// No description provided for @actionCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get actionCreateAccount;

  /// No description provided for @actionForgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get actionForgotPassword;

  /// No description provided for @actionHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Sign in'**
  String get actionHaveAccount;

  /// No description provided for @actionCreateFirmAndTrial.
  ///
  /// In en, this message translates to:
  /// **'Create firm & start free trial'**
  String get actionCreateFirmAndTrial;

  /// No description provided for @actionBackToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get actionBackToSignIn;

  /// No description provided for @actionSendResetLink.
  ///
  /// In en, this message translates to:
  /// **'Send reset link'**
  String get actionSendResetLink;

  /// No description provided for @otpTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the code'**
  String get otpTitle;

  /// No description provided for @otpSentTo.
  ///
  /// In en, this message translates to:
  /// **'We sent a 6-digit code to {phone}.'**
  String otpSentTo(String phone);

  /// No description provided for @otpResendIn.
  ///
  /// In en, this message translates to:
  /// **'Resend code in {seconds}s'**
  String otpResendIn(int seconds);

  /// No description provided for @checkEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Check your email'**
  String get checkEmailTitle;

  /// No description provided for @checkEmailBody.
  ///
  /// In en, this message translates to:
  /// **'We sent a confirmation link to your email. Open it, then sign in.'**
  String get checkEmailBody;

  /// No description provided for @forgotPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset your password'**
  String get forgotPasswordTitle;

  /// No description provided for @forgotPasswordBody.
  ///
  /// In en, this message translates to:
  /// **'Enter your email and we\'ll send a reset link.'**
  String get forgotPasswordBody;

  /// No description provided for @resetLinkSent.
  ///
  /// In en, this message translates to:
  /// **'If an account exists for that email, a reset link is on its way.'**
  String get resetLinkSent;

  /// No description provided for @bannerTrialDaysLeft.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =0{Trial: ends today} =1{Trial: 1 day left} other{Trial: {days} days left}}'**
  String bannerTrialDaysLeft(int days);

  /// No description provided for @bannerFreeRolesOnly.
  ///
  /// In en, this message translates to:
  /// **'Read-only: renew your plan. Site staff can keep working until {date}.'**
  String bannerFreeRolesOnly(String date);

  /// No description provided for @bannerReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Read-only: renew your plan to continue.'**
  String get bannerReadOnly;

  /// No description provided for @bannerSuspended.
  ///
  /// In en, this message translates to:
  /// **'Account suspended: contact support.'**
  String get bannerSuspended;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navTeam.
  ///
  /// In en, this message translates to:
  /// **'Team'**
  String get navTeam;

  /// No description provided for @navProjects.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get navProjects;

  /// No description provided for @projectsNew.
  ///
  /// In en, this message translates to:
  /// **'New project'**
  String get projectsNew;

  /// No description provided for @projectsCreate.
  ///
  /// In en, this message translates to:
  /// **'Create project'**
  String get projectsCreate;

  /// No description provided for @projectsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No projects here yet.'**
  String get projectsEmpty;

  /// No description provided for @projectsFilterActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get projectsFilterActive;

  /// No description provided for @projectTarget.
  ///
  /// In en, this message translates to:
  /// **'Target {date}'**
  String projectTarget(String date);

  /// No description provided for @projectOpenSnags.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 open snag} other{{count} open snags}}'**
  String projectOpenSnags(int count);

  /// No description provided for @projectOpenIssues.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 open issue} other{{count} open issues}}'**
  String projectOpenIssues(int count);

  /// No description provided for @projectName.
  ///
  /// In en, this message translates to:
  /// **'Project name'**
  String get projectName;

  /// No description provided for @projectClientName.
  ///
  /// In en, this message translates to:
  /// **'Client name'**
  String get projectClientName;

  /// No description provided for @projectClientMobile.
  ///
  /// In en, this message translates to:
  /// **'Client mobile'**
  String get projectClientMobile;

  /// No description provided for @projectClientEmail.
  ///
  /// In en, this message translates to:
  /// **'Client email'**
  String get projectClientEmail;

  /// No description provided for @projectSiteAddress.
  ///
  /// In en, this message translates to:
  /// **'Site address'**
  String get projectSiteAddress;

  /// No description provided for @projectLocationNotSet.
  ///
  /// In en, this message translates to:
  /// **'Site location not set'**
  String get projectLocationNotSet;

  /// No description provided for @projectLocationSet.
  ///
  /// In en, this message translates to:
  /// **'Location set ✓ {lat}, {lng}'**
  String projectLocationSet(String lat, String lng);

  /// No description provided for @projectUseMyLocation.
  ///
  /// In en, this message translates to:
  /// **'Use my current location'**
  String get projectUseMyLocation;

  /// No description provided for @locationUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get your location. Check location permission and try again.'**
  String get locationUnavailable;

  /// No description provided for @projectGeofence.
  ///
  /// In en, this message translates to:
  /// **'Attendance radius (metres)'**
  String get projectGeofence;

  /// No description provided for @projectGeofenceRange.
  ///
  /// In en, this message translates to:
  /// **'Use 20 to 1000 metres.'**
  String get projectGeofenceRange;

  /// No description provided for @projectType.
  ///
  /// In en, this message translates to:
  /// **'Project type'**
  String get projectType;

  /// No description provided for @projectArea.
  ///
  /// In en, this message translates to:
  /// **'Area (sq ft)'**
  String get projectArea;

  /// No description provided for @projectBudget.
  ///
  /// In en, this message translates to:
  /// **'Budget'**
  String get projectBudget;

  /// No description provided for @projectStartDate.
  ///
  /// In en, this message translates to:
  /// **'Start date'**
  String get projectStartDate;

  /// No description provided for @projectTargetDate.
  ///
  /// In en, this message translates to:
  /// **'Target date'**
  String get projectTargetDate;

  /// No description provided for @projectTemplate.
  ///
  /// In en, this message translates to:
  /// **'Template'**
  String get projectTemplate;

  /// No description provided for @projectTypeResidential.
  ///
  /// In en, this message translates to:
  /// **'Residential'**
  String get projectTypeResidential;

  /// No description provided for @projectTypeCommercial.
  ///
  /// In en, this message translates to:
  /// **'Commercial'**
  String get projectTypeCommercial;

  /// No description provided for @projectTypeOffice.
  ///
  /// In en, this message translates to:
  /// **'Office'**
  String get projectTypeOffice;

  /// No description provided for @projectTypeRetail.
  ///
  /// In en, this message translates to:
  /// **'Retail'**
  String get projectTypeRetail;

  /// No description provided for @projectTypeHospitality.
  ///
  /// In en, this message translates to:
  /// **'Hospitality'**
  String get projectTypeHospitality;

  /// No description provided for @projectStatusPlanning.
  ///
  /// In en, this message translates to:
  /// **'Planning'**
  String get projectStatusPlanning;

  /// No description provided for @projectStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get projectStatusActive;

  /// No description provided for @projectStatusOnHold.
  ///
  /// In en, this message translates to:
  /// **'On hold'**
  String get projectStatusOnHold;

  /// No description provided for @projectStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get projectStatusCompleted;

  /// No description provided for @projectStatusArchived.
  ///
  /// In en, this message translates to:
  /// **'Archived'**
  String get projectStatusArchived;

  /// No description provided for @healthGreen.
  ///
  /// In en, this message translates to:
  /// **'On track'**
  String get healthGreen;

  /// No description provided for @healthAmber.
  ///
  /// In en, this message translates to:
  /// **'Needs attention'**
  String get healthAmber;

  /// No description provided for @healthRed.
  ///
  /// In en, this message translates to:
  /// **'At risk'**
  String get healthRed;

  /// No description provided for @activityNotStarted.
  ///
  /// In en, this message translates to:
  /// **'Not started'**
  String get activityNotStarted;

  /// No description provided for @activityInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get activityInProgress;

  /// No description provided for @activityOnHold.
  ///
  /// In en, this message translates to:
  /// **'On hold'**
  String get activityOnHold;

  /// No description provided for @activityDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get activityDone;

  /// No description provided for @activitySkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get activitySkipped;

  /// No description provided for @templatesTitle.
  ///
  /// In en, this message translates to:
  /// **'Templates'**
  String get templatesTitle;

  /// No description provided for @activityOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get activityOverdue;

  /// No description provided for @phaseLabel.
  ///
  /// In en, this message translates to:
  /// **'Phase {n}'**
  String phaseLabel(int n);

  /// No description provided for @openSnagList.
  ///
  /// In en, this message translates to:
  /// **'Open snag list'**
  String get openSnagList;

  /// No description provided for @progressPercent.
  ///
  /// In en, this message translates to:
  /// **'Progress {pct}%'**
  String progressPercent(int pct);

  /// No description provided for @progressNote.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get progressNote;

  /// No description provided for @progressAddPhotos.
  ///
  /// In en, this message translates to:
  /// **'Add photos'**
  String get progressAddPhotos;

  /// No description provided for @progressPhotosChosen.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo} other{{count} photos}}'**
  String progressPhotosChosen(int count);

  /// No description provided for @progressLog.
  ///
  /// In en, this message translates to:
  /// **'Progress log'**
  String get progressLog;

  /// No description provided for @projectStarts.
  ///
  /// In en, this message translates to:
  /// **'Starts {date}'**
  String projectStarts(String date);

  /// No description provided for @activitiesMoved.
  ///
  /// In en, this message translates to:
  /// **'Moved {count} activities to keep the order.'**
  String activitiesMoved(int count);

  /// No description provided for @activityEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit activity {code}'**
  String activityEditTitle(String code);

  /// No description provided for @activityName.
  ///
  /// In en, this message translates to:
  /// **'Activity name'**
  String get activityName;

  /// No description provided for @activityRooms.
  ///
  /// In en, this message translates to:
  /// **'Rooms'**
  String get activityRooms;

  /// No description provided for @activityRoomsHint.
  ///
  /// In en, this message translates to:
  /// **'Separate rooms with commas, e.g. Kitchen, Master Bedroom'**
  String get activityRoomsHint;

  /// No description provided for @activityOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get activityOwner;

  /// No description provided for @activityNoOwner.
  ///
  /// In en, this message translates to:
  /// **'No owner'**
  String get activityNoOwner;

  /// No description provided for @activityNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get activityNotes;

  /// No description provided for @activityOptional.
  ///
  /// In en, this message translates to:
  /// **'Optional (can be skipped)'**
  String get activityOptional;

  /// No description provided for @activityStart.
  ///
  /// In en, this message translates to:
  /// **'Planned start'**
  String get activityStart;

  /// No description provided for @activityEnd.
  ///
  /// In en, this message translates to:
  /// **'Planned end'**
  String get activityEnd;

  /// No description provided for @activityDays.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get activityDays;

  /// No description provided for @activityDependsOn.
  ///
  /// In en, this message translates to:
  /// **'Waits for'**
  String get activityDependsOn;

  /// No description provided for @activitySubtaskName.
  ///
  /// In en, this message translates to:
  /// **'New sub-task'**
  String get activitySubtaskName;

  /// No description provided for @activityAddSubtask.
  ///
  /// In en, this message translates to:
  /// **'Add sub-task'**
  String get activityAddSubtask;

  /// No description provided for @activityMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get activityMoveUp;

  /// No description provided for @activityMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get activityMoveDown;

  /// No description provided for @activityDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String activityDeleteTitle(String name);

  /// No description provided for @activityDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Its sub-tasks and progress log are deleted too.'**
  String get activityDeleteBody;

  /// No description provided for @actionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDelete;

  /// No description provided for @actionAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get actionAdd;

  /// No description provided for @planEditMode.
  ///
  /// In en, this message translates to:
  /// **'Edit plan'**
  String get planEditMode;

  /// No description provided for @planViewChecklist.
  ///
  /// In en, this message translates to:
  /// **'Checklist'**
  String get planViewChecklist;

  /// No description provided for @planViewTimeline.
  ///
  /// In en, this message translates to:
  /// **'Timeline'**
  String get planViewTimeline;

  /// No description provided for @ganttZoom.
  ///
  /// In en, this message translates to:
  /// **'Zoom'**
  String get ganttZoom;

  /// No description provided for @planAddActivity.
  ///
  /// In en, this message translates to:
  /// **'Add activity'**
  String get planAddActivity;

  /// No description provided for @planAddPhase.
  ///
  /// In en, this message translates to:
  /// **'Add phase'**
  String get planAddPhase;

  /// No description provided for @planPhase.
  ///
  /// In en, this message translates to:
  /// **'Phase'**
  String get planPhase;

  /// No description provided for @planSaveTemplate.
  ///
  /// In en, this message translates to:
  /// **'Save as template'**
  String get planSaveTemplate;

  /// No description provided for @templateName.
  ///
  /// In en, this message translates to:
  /// **'Template name'**
  String get templateName;

  /// No description provided for @templatesBody.
  ///
  /// In en, this message translates to:
  /// **'New projects copy the default template. Save a project as a template from its Plan tab.'**
  String get templatesBody;

  /// No description provided for @templateDefault.
  ///
  /// In en, this message translates to:
  /// **'Default for new projects'**
  String get templateDefault;

  /// No description provided for @templateMakeDefault.
  ///
  /// In en, this message translates to:
  /// **'Make default'**
  String get templateMakeDefault;

  /// No description provided for @templateKeepOne.
  ///
  /// In en, this message translates to:
  /// **'Keep at least one template.'**
  String get templateKeepOne;

  /// No description provided for @snagAdd.
  ///
  /// In en, this message translates to:
  /// **'Add snag'**
  String get snagAdd;

  /// No description provided for @snagTitle.
  ///
  /// In en, this message translates to:
  /// **'What needs fixing'**
  String get snagTitle;

  /// No description provided for @snagRoom.
  ///
  /// In en, this message translates to:
  /// **'Room'**
  String get snagRoom;

  /// No description provided for @snagDue.
  ///
  /// In en, this message translates to:
  /// **'Fix by'**
  String get snagDue;

  /// No description provided for @snagDueOn.
  ///
  /// In en, this message translates to:
  /// **'Fix by {date}'**
  String snagDueOn(String date);

  /// No description provided for @snagsOpenBanner.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 open snag: Snag Rectification can\'t be finished yet.} other{{count} open snags: Snag Rectification can\'t be finished yet.}}'**
  String snagsOpenBanner(int count);

  /// No description provided for @snagsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No snags. Add them during the client walkthrough.'**
  String get snagsEmpty;

  /// No description provided for @snagNoWalkthrough.
  ///
  /// In en, this message translates to:
  /// **'This project has no client walkthrough activity, so snags can\'t be added.'**
  String get snagNoWalkthrough;

  /// No description provided for @issueAdd.
  ///
  /// In en, this message translates to:
  /// **'Raise issue'**
  String get issueAdd;

  /// No description provided for @issueTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get issueTitle;

  /// No description provided for @issueDescription.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get issueDescription;

  /// No description provided for @issueActivity.
  ///
  /// In en, this message translates to:
  /// **'Linked activity'**
  String get issueActivity;

  /// No description provided for @issueNoActivity.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get issueNoActivity;

  /// No description provided for @issueOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get issueOpen;

  /// No description provided for @issueClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get issueClosed;

  /// No description provided for @issuesEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing here.'**
  String get issuesEmpty;

  /// No description provided for @variationAdd.
  ///
  /// In en, this message translates to:
  /// **'Add variation'**
  String get variationAdd;

  /// No description provided for @variationAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get variationAmount;

  /// No description provided for @variationReduction.
  ///
  /// In en, this message translates to:
  /// **'This reduces the contract (credit)'**
  String get variationReduction;

  /// No description provided for @variationDraft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get variationDraft;

  /// No description provided for @variationApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get variationApproved;

  /// No description provided for @variationRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get variationRejected;

  /// No description provided for @variationApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get variationApprove;

  /// No description provided for @variationReject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get variationReject;

  /// No description provided for @variationsApprovedTotal.
  ///
  /// In en, this message translates to:
  /// **'Approved total {amount}'**
  String variationsApprovedTotal(String amount);

  /// No description provided for @variationsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No variations yet.'**
  String get variationsEmpty;

  /// No description provided for @galleryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No photos yet. Photos added with progress updates, snags and issues appear here.'**
  String get galleryEmpty;

  /// No description provided for @filesUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload file'**
  String get filesUpload;

  /// No description provided for @filesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No files yet. Upload drawings, quotations and other documents.'**
  String get filesEmpty;

  /// No description provided for @commentsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No comments yet.'**
  String get commentsEmpty;

  /// No description provided for @commentsHint.
  ///
  /// In en, this message translates to:
  /// **'Write a comment'**
  String get commentsHint;

  /// No description provided for @commentsSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get commentsSend;

  /// No description provided for @commentsFormerMember.
  ///
  /// In en, this message translates to:
  /// **'Former member'**
  String get commentsFormerMember;

  /// No description provided for @projectTeamTitle.
  ///
  /// In en, this message translates to:
  /// **'On this project'**
  String get projectTeamTitle;

  /// No description provided for @projectTeamAdd.
  ///
  /// In en, this message translates to:
  /// **'Add from your team'**
  String get projectTeamAdd;

  /// No description provided for @projectTeamRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from project'**
  String get projectTeamRemove;

  /// No description provided for @settingsStatus.
  ///
  /// In en, this message translates to:
  /// **'Project status'**
  String get settingsStatus;

  /// No description provided for @settingsDetails.
  ///
  /// In en, this message translates to:
  /// **'Project details'**
  String get settingsDetails;

  /// No description provided for @settingsStatusConfirm.
  ///
  /// In en, this message translates to:
  /// **'Mark as {status}?'**
  String settingsStatusConfirm(String status);

  /// No description provided for @settingsArchiveBody.
  ///
  /// In en, this message translates to:
  /// **'Archived projects are hidden from the active list and free a project slot. You can reactivate it later if a slot is free.'**
  String get settingsArchiveBody;

  /// No description provided for @settingsCompleteBody.
  ///
  /// In en, this message translates to:
  /// **'Completed projects free a project slot and stay visible under Completed.'**
  String get settingsCompleteBody;

  /// No description provided for @tabPlan.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get tabPlan;

  /// No description provided for @tabSnags.
  ///
  /// In en, this message translates to:
  /// **'Snags'**
  String get tabSnags;

  /// No description provided for @tabIssues.
  ///
  /// In en, this message translates to:
  /// **'Issues'**
  String get tabIssues;

  /// No description provided for @tabVariations.
  ///
  /// In en, this message translates to:
  /// **'Variations'**
  String get tabVariations;

  /// No description provided for @tabGallery.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get tabGallery;

  /// No description provided for @tabFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get tabFiles;

  /// No description provided for @tabComments.
  ///
  /// In en, this message translates to:
  /// **'Comments'**
  String get tabComments;

  /// No description provided for @tabTeam.
  ///
  /// In en, this message translates to:
  /// **'Team'**
  String get tabTeam;

  /// No description provided for @tabSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get tabSettings;

  /// No description provided for @homeProjectsTileBody.
  ///
  /// In en, this message translates to:
  /// **'Plans, progress and snags.'**
  String get homeProjectsTileBody;

  /// No description provided for @navOwnerConsole.
  ///
  /// In en, this message translates to:
  /// **'Owner console'**
  String get navOwnerConsole;

  /// No description provided for @actionSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get actionSignOut;

  /// No description provided for @actionRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get actionRetry;

  /// No description provided for @splashLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your workspace. Check your connection.'**
  String get splashLoadError;

  /// No description provided for @createFirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up your firm'**
  String get createFirmTitle;

  /// No description provided for @createFirmBody.
  ///
  /// In en, this message translates to:
  /// **'Create your firm to start a 14-day free trial.'**
  String get createFirmBody;

  /// No description provided for @actionCreateFirm.
  ///
  /// In en, this message translates to:
  /// **'Create firm'**
  String get actionCreateFirm;

  /// No description provided for @selectFirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a firm'**
  String get selectFirmTitle;

  /// No description provided for @selectFirmBody.
  ///
  /// In en, this message translates to:
  /// **'You belong to more than one firm. Pick one to work in.'**
  String get selectFirmBody;

  /// No description provided for @switchFirm.
  ///
  /// In en, this message translates to:
  /// **'Switch firm'**
  String get switchFirm;

  /// No description provided for @homeWelcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome to {firm}'**
  String homeWelcome(String firm);

  /// No description provided for @homeTeamTileBody.
  ///
  /// In en, this message translates to:
  /// **'Invite people and set their roles.'**
  String get homeTeamTileBody;

  /// No description provided for @homeOwnerTileBody.
  ///
  /// In en, this message translates to:
  /// **'All firms, plans and trials.'**
  String get homeOwnerTileBody;

  /// No description provided for @roleAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get roleAdmin;

  /// No description provided for @roleProjectManager.
  ///
  /// In en, this message translates to:
  /// **'Project manager'**
  String get roleProjectManager;

  /// No description provided for @roleDesigner.
  ///
  /// In en, this message translates to:
  /// **'Designer'**
  String get roleDesigner;

  /// No description provided for @rolePurchaseManager.
  ///
  /// In en, this message translates to:
  /// **'Purchase manager'**
  String get rolePurchaseManager;

  /// No description provided for @roleSiteEngineer.
  ///
  /// In en, this message translates to:
  /// **'Site engineer'**
  String get roleSiteEngineer;

  /// No description provided for @roleAccountant.
  ///
  /// In en, this message translates to:
  /// **'Accountant'**
  String get roleAccountant;

  /// No description provided for @roleRider.
  ///
  /// In en, this message translates to:
  /// **'Rider'**
  String get roleRider;

  /// No description provided for @roleLabour.
  ///
  /// In en, this message translates to:
  /// **'Labour'**
  String get roleLabour;

  /// No description provided for @roleContractor.
  ///
  /// In en, this message translates to:
  /// **'Contractor'**
  String get roleContractor;

  /// No description provided for @roleClient.
  ///
  /// In en, this message translates to:
  /// **'Client'**
  String get roleClient;

  /// No description provided for @teamCoreSeats.
  ///
  /// In en, this message translates to:
  /// **'Core users {used} / {limit}'**
  String teamCoreSeats(int used, int limit);

  /// No description provided for @teamCoreSeatsUnlimited.
  ///
  /// In en, this message translates to:
  /// **'Core users {used} / unlimited'**
  String teamCoreSeatsUnlimited(int used);

  /// No description provided for @membersSection.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get membersSection;

  /// No description provided for @invitePendingSection.
  ///
  /// In en, this message translates to:
  /// **'Waiting to join'**
  String get invitePendingSection;

  /// No description provided for @actionInvite.
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get actionInvite;

  /// No description provided for @inviteTitle.
  ///
  /// In en, this message translates to:
  /// **'Invite someone'**
  String get inviteTitle;

  /// No description provided for @inviteContactHint.
  ///
  /// In en, this message translates to:
  /// **'Add an email, a mobile number, or both. They join when they sign in with it.'**
  String get inviteContactHint;

  /// No description provided for @inviteSeatHint.
  ///
  /// In en, this message translates to:
  /// **'Uses one paid seat.'**
  String get inviteSeatHint;

  /// No description provided for @inviteSent.
  ///
  /// In en, this message translates to:
  /// **'Invitation saved. They join when they sign in with that email or number.'**
  String get inviteSent;

  /// No description provided for @rolesPaidSeats.
  ///
  /// In en, this message translates to:
  /// **'Paid seats'**
  String get rolesPaidSeats;

  /// No description provided for @rolesFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get rolesFree;

  /// No description provided for @actionSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get actionSave;

  /// No description provided for @actionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// No description provided for @actionRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from firm'**
  String get actionRemove;

  /// No description provided for @actionCancelInvite.
  ///
  /// In en, this message translates to:
  /// **'Cancel invite'**
  String get actionCancelInvite;

  /// No description provided for @confirmRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String confirmRemoveTitle(String name);

  /// No description provided for @confirmRemoveBody.
  ///
  /// In en, this message translates to:
  /// **'They lose access to this firm straight away.'**
  String get confirmRemoveBody;

  /// No description provided for @rolePermissionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Role permissions'**
  String get rolePermissionsTitle;

  /// No description provided for @rolePermissionsBody.
  ///
  /// In en, this message translates to:
  /// **'Admins always have every permission.'**
  String get rolePermissionsBody;

  /// No description provided for @statusTrial.
  ///
  /// In en, this message translates to:
  /// **'Trial'**
  String get statusTrial;

  /// No description provided for @statusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get statusActive;

  /// No description provided for @statusPastDue.
  ///
  /// In en, this message translates to:
  /// **'Past due'**
  String get statusPastDue;

  /// No description provided for @statusSuspended.
  ///
  /// In en, this message translates to:
  /// **'Suspended'**
  String get statusSuspended;

  /// No description provided for @statusFreeForever.
  ///
  /// In en, this message translates to:
  /// **'Free forever'**
  String get statusFreeForever;

  /// No description provided for @ownerSearch.
  ///
  /// In en, this message translates to:
  /// **'Search firms or owner email'**
  String get ownerSearch;

  /// No description provided for @ownerFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get ownerFilterAll;

  /// No description provided for @ownerColFirm.
  ///
  /// In en, this message translates to:
  /// **'Firm'**
  String get ownerColFirm;

  /// No description provided for @ownerColStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get ownerColStatus;

  /// No description provided for @ownerColPlan.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get ownerColPlan;

  /// No description provided for @ownerColCoreUsers.
  ///
  /// In en, this message translates to:
  /// **'Core users'**
  String get ownerColCoreUsers;

  /// No description provided for @ownerColMembers.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get ownerColMembers;

  /// No description provided for @ownerColProjects.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get ownerColProjects;

  /// No description provided for @ownerProjectsShort.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 project} other{{count} projects}}'**
  String ownerProjectsShort(int count);

  /// No description provided for @projectsSeats.
  ///
  /// In en, this message translates to:
  /// **'Projects {used} / {limit}'**
  String projectsSeats(int used, int limit);

  /// No description provided for @projectsSeatsUnlimited.
  ///
  /// In en, this message translates to:
  /// **'Projects {used} / unlimited'**
  String projectsSeatsUnlimited(int used);

  /// No description provided for @ownerColStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage (MB)'**
  String get ownerColStorage;

  /// No description provided for @ownerColOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get ownerColOwner;

  /// No description provided for @ownerColCreated.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get ownerColCreated;

  /// No description provided for @ownerColTrialEnds.
  ///
  /// In en, this message translates to:
  /// **'Trial ends'**
  String get ownerColTrialEnds;

  /// No description provided for @ownerCoreUsersShort.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 core user} other{{count} core users}}'**
  String ownerCoreUsersShort(int count);

  /// No description provided for @ownerTrialEnds.
  ///
  /// In en, this message translates to:
  /// **'Trial ends {date}'**
  String ownerTrialEnds(String date);

  /// No description provided for @ownerExtendTrial.
  ///
  /// In en, this message translates to:
  /// **'Extend trial'**
  String get ownerExtendTrial;

  /// No description provided for @ownerDays.
  ///
  /// In en, this message translates to:
  /// **'{days} days'**
  String ownerDays(int days);

  /// No description provided for @ownerSetStatus.
  ///
  /// In en, this message translates to:
  /// **'Set status'**
  String get ownerSetStatus;

  /// No description provided for @ownerConfirmStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Change status to {status}?'**
  String ownerConfirmStatusTitle(String status);

  /// No description provided for @ownerConfirmStatusBody.
  ///
  /// In en, this message translates to:
  /// **'This changes what the firm can do straight away.'**
  String get ownerConfirmStatusBody;

  /// No description provided for @ownerChangePlan.
  ///
  /// In en, this message translates to:
  /// **'Plan and extras'**
  String get ownerChangePlan;

  /// No description provided for @ownerExtraUsers.
  ///
  /// In en, this message translates to:
  /// **'Extra core users'**
  String get ownerExtraUsers;

  /// No description provided for @ownerExtraProjects.
  ///
  /// In en, this message translates to:
  /// **'Extra projects'**
  String get ownerExtraProjects;

  /// No description provided for @ownerExport.
  ///
  /// In en, this message translates to:
  /// **'Export data'**
  String get ownerExport;

  /// No description provided for @ownerExportBody.
  ///
  /// In en, this message translates to:
  /// **'Download everything this firm has stored, as a JSON file.'**
  String get ownerExportBody;

  /// No description provided for @ownerExported.
  ///
  /// In en, this message translates to:
  /// **'Export saved.'**
  String get ownerExported;

  /// No description provided for @ownerSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved.'**
  String get ownerSaved;

  /// No description provided for @platformSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Seller details'**
  String get platformSettingsTitle;

  /// No description provided for @platformSettingsBody.
  ///
  /// In en, this message translates to:
  /// **'Printed on subscription GST invoices. The state decides CGST/SGST or IGST.'**
  String get platformSettingsBody;

  /// No description provided for @settingsLegalName.
  ///
  /// In en, this message translates to:
  /// **'Legal name'**
  String get settingsLegalName;

  /// No description provided for @settingsGstin.
  ///
  /// In en, this message translates to:
  /// **'GSTIN'**
  String get settingsGstin;

  /// No description provided for @settingsStateCode.
  ///
  /// In en, this message translates to:
  /// **'State code (2 digits)'**
  String get settingsStateCode;

  /// No description provided for @importTitle.
  ///
  /// In en, this message translates to:
  /// **'Import from Excel'**
  String get importTitle;

  /// No description provided for @importBadFile.
  ///
  /// In en, this message translates to:
  /// **'This file isn\'t an Excel (.xlsx) workbook.'**
  String get importBadFile;

  /// No description provided for @importSheet.
  ///
  /// In en, this message translates to:
  /// **'Sheet'**
  String get importSheet;

  /// No description provided for @importHeaderRow.
  ///
  /// In en, this message translates to:
  /// **'Header row'**
  String get importHeaderRow;

  /// No description provided for @importRowN.
  ///
  /// In en, this message translates to:
  /// **'Row {n}'**
  String importRowN(int n);

  /// No description provided for @importNotUsed.
  ///
  /// In en, this message translates to:
  /// **'— not used —'**
  String get importNotUsed;

  /// No description provided for @importRequiredHint.
  ///
  /// In en, this message translates to:
  /// **'* required'**
  String get importRequiredHint;

  /// No description provided for @importPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get importPreview;

  /// No description provided for @importNoRows.
  ///
  /// In en, this message translates to:
  /// **'No rows to import yet. Match the columns above.'**
  String get importNoRows;

  /// No description provided for @importRowsButton.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Import 1 row} other{Import {count} rows}}'**
  String importRowsButton(int count);

  /// No description provided for @importDone.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Nothing new imported.} =1{Imported 1 row.} other{Imported {count} rows.}}'**
  String importDone(int count);

  /// No description provided for @itemName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get itemName;

  /// No description provided for @itemUnit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get itemUnit;

  /// No description provided for @itemCode.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get itemCode;

  /// No description provided for @itemBrand.
  ///
  /// In en, this message translates to:
  /// **'Brand'**
  String get itemBrand;

  /// No description provided for @itemSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get itemSize;

  /// No description provided for @itemColour.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get itemColour;

  /// No description provided for @itemCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get itemCategory;

  /// No description provided for @itemRate.
  ///
  /// In en, this message translates to:
  /// **'Rate (₹)'**
  String get itemRate;

  /// No description provided for @catalogueSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search name, code, brand, size…'**
  String get catalogueSearchHint;

  /// No description provided for @catalogueAdd.
  ///
  /// In en, this message translates to:
  /// **'Add item'**
  String get catalogueAdd;

  /// No description provided for @catalogueMerge.
  ///
  /// In en, this message translates to:
  /// **'Merge duplicates'**
  String get catalogueMerge;

  /// No description provided for @catalogueMergeHelp.
  ///
  /// In en, this message translates to:
  /// **'Pick the item to keep, then tick its duplicates. Their requests, stock and minimums move to the kept item.'**
  String get catalogueMergeHelp;

  /// No description provided for @catalogueMergeKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep'**
  String get catalogueMergeKeep;

  /// No description provided for @catalogueMergeTake.
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get catalogueMergeTake;

  /// No description provided for @catalogueMergeConfirm.
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get catalogueMergeConfirm;

  /// No description provided for @catalogueEmpty.
  ///
  /// In en, this message translates to:
  /// **'No items yet. Add one or import a spreadsheet.'**
  String get catalogueEmpty;

  /// No description provided for @catalogueItemNew.
  ///
  /// In en, this message translates to:
  /// **'New item'**
  String get catalogueItemNew;

  /// No description provided for @catalogueItemEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit item'**
  String get catalogueItemEdit;

  /// No description provided for @urgencyJet.
  ///
  /// In en, this message translates to:
  /// **'Jet (1 hour)'**
  String get urgencyJet;

  /// No description provided for @urgencyTurbo.
  ///
  /// In en, this message translates to:
  /// **'Turbo (4 hours)'**
  String get urgencyTurbo;

  /// No description provided for @urgencyNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal (about a day)'**
  String get urgencyNormal;

  /// No description provided for @requestStatusDraft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get requestStatusDraft;

  /// No description provided for @requestStatusPendingApproval.
  ///
  /// In en, this message translates to:
  /// **'Pending Approval'**
  String get requestStatusPendingApproval;

  /// No description provided for @requestStatusApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get requestStatusApproved;

  /// No description provided for @requestStatusWaitingDelivery.
  ///
  /// In en, this message translates to:
  /// **'Waiting Delivery'**
  String get requestStatusWaitingDelivery;

  /// No description provided for @requestStatusPickedUp.
  ///
  /// In en, this message translates to:
  /// **'Picked Up'**
  String get requestStatusPickedUp;

  /// No description provided for @requestStatusDeliveredBillPending.
  ///
  /// In en, this message translates to:
  /// **'Delivered – Bill Pending'**
  String get requestStatusDeliveredBillPending;

  /// No description provided for @requestStatusDeliveredBillUploaded.
  ///
  /// In en, this message translates to:
  /// **'Delivered – Bill Uploaded'**
  String get requestStatusDeliveredBillUploaded;

  /// No description provided for @requestStatusVerified.
  ///
  /// In en, this message translates to:
  /// **'Verified'**
  String get requestStatusVerified;

  /// No description provided for @requestStatusRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get requestStatusRejected;

  /// No description provided for @requestStatusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get requestStatusCancelled;

  /// No description provided for @billGst.
  ///
  /// In en, this message translates to:
  /// **'GST bill'**
  String get billGst;

  /// No description provided for @billNonGst.
  ///
  /// In en, this message translates to:
  /// **'Non-GST bill'**
  String get billNonGst;

  /// No description provided for @billNone.
  ///
  /// In en, this message translates to:
  /// **'No bill'**
  String get billNone;

  /// No description provided for @paymentAdvance.
  ///
  /// In en, this message translates to:
  /// **'Advance'**
  String get paymentAdvance;

  /// No description provided for @paymentCredit.
  ///
  /// In en, this message translates to:
  /// **'Credit'**
  String get paymentCredit;

  /// No description provided for @moveDelivery.
  ///
  /// In en, this message translates to:
  /// **'Delivery'**
  String get moveDelivery;

  /// No description provided for @moveTransferOut.
  ///
  /// In en, this message translates to:
  /// **'Transfer out'**
  String get moveTransferOut;

  /// No description provided for @moveTransferIn.
  ///
  /// In en, this message translates to:
  /// **'Transfer in'**
  String get moveTransferIn;

  /// No description provided for @moveAdjustment.
  ///
  /// In en, this message translates to:
  /// **'Correction'**
  String get moveAdjustment;

  /// No description provided for @moveDisposal.
  ///
  /// In en, this message translates to:
  /// **'Disposal'**
  String get moveDisposal;

  /// No description provided for @moveReturnIn.
  ///
  /// In en, this message translates to:
  /// **'Returned from job work'**
  String get moveReturnIn;

  /// No description provided for @transferRequested.
  ///
  /// In en, this message translates to:
  /// **'Requested'**
  String get transferRequested;

  /// No description provided for @transferPickedUp.
  ///
  /// In en, this message translates to:
  /// **'In transit'**
  String get transferPickedUp;

  /// No description provided for @transferReceived.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get transferReceived;

  /// No description provided for @transferCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get transferCancelled;

  /// No description provided for @requestNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New material request'**
  String get requestNewTitle;

  /// No description provided for @requestEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit request'**
  String get requestEditTitle;

  /// No description provided for @requestLocation.
  ///
  /// In en, this message translates to:
  /// **'For (site or store)'**
  String get requestLocation;

  /// No description provided for @requestUrgency.
  ///
  /// In en, this message translates to:
  /// **'Urgency'**
  String get requestUrgency;

  /// No description provided for @requestItems.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get requestItems;

  /// No description provided for @requestAddItem.
  ///
  /// In en, this message translates to:
  /// **'Add an item from the catalogue'**
  String get requestAddItem;

  /// No description provided for @requestQty.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get requestQty;

  /// No description provided for @requestQtyInvalid.
  ///
  /// In en, this message translates to:
  /// **'Above 0, up to 3 decimals'**
  String get requestQtyInvalid;

  /// No description provided for @requestRate.
  ///
  /// In en, this message translates to:
  /// **'Rate'**
  String get requestRate;

  /// No description provided for @requestRemarks.
  ///
  /// In en, this message translates to:
  /// **'Remarks'**
  String get requestRemarks;

  /// No description provided for @requestWhatIsNeeded.
  ///
  /// In en, this message translates to:
  /// **'What\'s needed (for example 10 bags of putty)'**
  String get requestWhatIsNeeded;

  /// No description provided for @requestAddPhotoRequired.
  ///
  /// In en, this message translates to:
  /// **'Add a photo *'**
  String get requestAddPhotoRequired;

  /// No description provided for @requestSaveDraft.
  ///
  /// In en, this message translates to:
  /// **'Save draft'**
  String get requestSaveDraft;

  /// No description provided for @requestSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit for approval'**
  String get requestSubmit;

  /// No description provided for @requestRecentCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Ordered once here in the last 14 days} other{Ordered {count} times here in the last 14 days}}'**
  String requestRecentCount(int count);

  /// No description provided for @requestRecentLast.
  ///
  /// In en, this message translates to:
  /// **'last {rate}/{unit}'**
  String requestRecentLast(String rate, String unit);

  /// No description provided for @requestRecentFrom.
  ///
  /// In en, this message translates to:
  /// **'from {vendor}'**
  String requestRecentFrom(String vendor);

  /// No description provided for @progressOrderMaterial.
  ///
  /// In en, this message translates to:
  /// **'Order material'**
  String get progressOrderMaterial;

  /// No description provided for @navMaterials.
  ///
  /// In en, this message translates to:
  /// **'Materials'**
  String get navMaterials;

  /// No description provided for @actionOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get actionOpen;

  /// No description provided for @actionBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get actionBack;

  /// No description provided for @materialsTabRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get materialsTabRequests;

  /// No description provided for @materialsTabApprovals.
  ///
  /// In en, this message translates to:
  /// **'Approvals'**
  String get materialsTabApprovals;

  /// No description provided for @materialsTabCatalogue.
  ///
  /// In en, this message translates to:
  /// **'Catalogue'**
  String get materialsTabCatalogue;

  /// No description provided for @requestNewShort.
  ///
  /// In en, this message translates to:
  /// **'New request'**
  String get requestNewShort;

  /// No description provided for @requestTitle.
  ///
  /// In en, this message translates to:
  /// **'Material request'**
  String get requestTitle;

  /// No description provided for @requestFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get requestFilterAll;

  /// No description provided for @requestFilterMine.
  ///
  /// In en, this message translates to:
  /// **'Mine'**
  String get requestFilterMine;

  /// No description provided for @requestFilterToApprove.
  ///
  /// In en, this message translates to:
  /// **'To approve'**
  String get requestFilterToApprove;

  /// No description provided for @requestFilterToBuy.
  ///
  /// In en, this message translates to:
  /// **'To buy'**
  String get requestFilterToBuy;

  /// No description provided for @requestFilterDeliveries.
  ///
  /// In en, this message translates to:
  /// **'My deliveries'**
  String get requestFilterDeliveries;

  /// No description provided for @requestListEmpty.
  ///
  /// In en, this message translates to:
  /// **'No requests here.'**
  String get requestListEmpty;

  /// No description provided for @requestLineCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{no items} =1{1 item} other{{count} items}}'**
  String requestLineCount(int count);

  /// No description provided for @requestWaitingDays.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{Waiting 1 day} other{Waiting {days} days}}'**
  String requestWaitingDays(int days);

  /// No description provided for @requestEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get requestEdit;

  /// No description provided for @requestApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get requestApprove;

  /// No description provided for @requestReject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get requestReject;

  /// No description provided for @requestAssign.
  ///
  /// In en, this message translates to:
  /// **'Assign rider and vendors'**
  String get requestAssign;

  /// No description provided for @requestPickedUp.
  ///
  /// In en, this message translates to:
  /// **'Picked up'**
  String get requestPickedUp;

  /// No description provided for @requestDeliver.
  ///
  /// In en, this message translates to:
  /// **'Record delivery'**
  String get requestDeliver;

  /// No description provided for @requestBill.
  ///
  /// In en, this message translates to:
  /// **'Record bill'**
  String get requestBill;

  /// No description provided for @requestVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get requestVerify;

  /// No description provided for @requestCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get requestCancel;

  /// No description provided for @requestCancelTitle.
  ///
  /// In en, this message translates to:
  /// **'Cancel {number}?'**
  String requestCancelTitle(String number);

  /// No description provided for @requestRejectTitle.
  ///
  /// In en, this message translates to:
  /// **'Reject request'**
  String get requestRejectTitle;

  /// No description provided for @requestRejectReason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get requestRejectReason;

  /// No description provided for @requestPhotoKind.
  ///
  /// In en, this message translates to:
  /// **'Photo request'**
  String get requestPhotoKind;

  /// No description provided for @requestRaisedBy.
  ///
  /// In en, this message translates to:
  /// **'Raised by {name}'**
  String requestRaisedBy(String name);

  /// No description provided for @requestRider.
  ///
  /// In en, this message translates to:
  /// **'Rider: {name}'**
  String requestRider(String name);

  /// No description provided for @requestBalanceOf.
  ///
  /// In en, this message translates to:
  /// **'Balance of {number}'**
  String requestBalanceOf(String number);

  /// No description provided for @requestRejectedBecause.
  ///
  /// In en, this message translates to:
  /// **'Rejected: {reason}'**
  String requestRejectedBecause(String reason);

  /// No description provided for @requestRateWrong.
  ///
  /// In en, this message translates to:
  /// **'Rate marked wrong'**
  String get requestRateWrong;

  /// No description provided for @requestRateOk.
  ///
  /// In en, this message translates to:
  /// **'Rate OK'**
  String get requestRateOk;

  /// No description provided for @requestRateWrongShort.
  ///
  /// In en, this message translates to:
  /// **'Wrong'**
  String get requestRateWrongShort;

  /// No description provided for @requestVendor.
  ///
  /// In en, this message translates to:
  /// **'Vendor: {name}'**
  String requestVendor(String name);

  /// No description provided for @requestUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get requestUnavailable;

  /// No description provided for @requestUnavailableShort.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get requestUnavailableShort;

  /// No description provided for @requestDelivered.
  ///
  /// In en, this message translates to:
  /// **'Delivered: {qty}'**
  String requestDelivered(String qty);

  /// No description provided for @requestOrdered.
  ///
  /// In en, this message translates to:
  /// **'Ordered {qty}'**
  String requestOrdered(String qty);

  /// No description provided for @requestArrived.
  ///
  /// In en, this message translates to:
  /// **'Arrived'**
  String get requestArrived;

  /// No description provided for @requestNoLines.
  ///
  /// In en, this message translates to:
  /// **'No items yet. An approver adds them from the photo.'**
  String get requestNoLines;

  /// No description provided for @requestFiles.
  ///
  /// In en, this message translates to:
  /// **'Photos and bills'**
  String get requestFiles;

  /// No description provided for @requestFilePhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get requestFilePhoto;

  /// No description provided for @requestFileDelivery.
  ///
  /// In en, this message translates to:
  /// **'Delivery photo'**
  String get requestFileDelivery;

  /// No description provided for @requestFileBill.
  ///
  /// In en, this message translates to:
  /// **'Bill'**
  String get requestFileBill;

  /// No description provided for @requestApproveTitle.
  ///
  /// In en, this message translates to:
  /// **'Approve {number}'**
  String requestApproveTitle(String number);

  /// No description provided for @requestApproveHelp.
  ///
  /// In en, this message translates to:
  /// **'Mark any rate that looks wrong. The purchase manager sees the mark.'**
  String get requestApproveHelp;

  /// No description provided for @requestRiderLabel.
  ///
  /// In en, this message translates to:
  /// **'Rider'**
  String get requestRiderLabel;

  /// No description provided for @requestVendorFor.
  ///
  /// In en, this message translates to:
  /// **'Vendor for {item}'**
  String requestVendorFor(String item);

  /// No description provided for @requestNoVendor.
  ///
  /// In en, this message translates to:
  /// **'No vendor yet'**
  String get requestNoVendor;

  /// No description provided for @vendorNew.
  ///
  /// In en, this message translates to:
  /// **'New vendor'**
  String get vendorNew;

  /// No description provided for @vendorName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get vendorName;

  /// No description provided for @requestDeliverHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter what arrived. Anything short or unavailable becomes a new draft for the balance.'**
  String get requestDeliverHelp;

  /// No description provided for @requestDeliveryPhoto.
  ///
  /// In en, this message translates to:
  /// **'Delivery photo *'**
  String get requestDeliveryPhoto;

  /// No description provided for @requestBillPhoto.
  ///
  /// In en, this message translates to:
  /// **'Bill photo *'**
  String get requestBillPhoto;

  /// No description provided for @requestBalanceSaved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Balance of 1 line saved as a new draft {number}} other{Balance of {count} lines saved as a new draft {number}}}'**
  String requestBalanceSaved(int count, String number);

  /// No description provided for @materialsTabStock.
  ///
  /// In en, this message translates to:
  /// **'Stock'**
  String get materialsTabStock;

  /// No description provided for @stockLocation.
  ///
  /// In en, this message translates to:
  /// **'Site or store'**
  String get stockLocation;

  /// No description provided for @stockNoLocations.
  ///
  /// In en, this message translates to:
  /// **'No sites or stores to show yet.'**
  String get stockNoLocations;

  /// No description provided for @stockEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing in stock here yet.'**
  String get stockEmpty;

  /// No description provided for @stockLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get stockLow;

  /// No description provided for @stockMinShort.
  ///
  /// In en, this message translates to:
  /// **'min {qty}'**
  String stockMinShort(String qty);

  /// No description provided for @stockWatch.
  ///
  /// In en, this message translates to:
  /// **'Watch this item'**
  String get stockWatch;

  /// No description provided for @stockAdjust.
  ///
  /// In en, this message translates to:
  /// **'Adjust'**
  String get stockAdjust;

  /// No description provided for @stockAdjustTitle.
  ///
  /// In en, this message translates to:
  /// **'Adjust {item}'**
  String stockAdjustTitle(String item);

  /// No description provided for @stockNow.
  ///
  /// In en, this message translates to:
  /// **'Now: {qty}'**
  String stockNow(String qty);

  /// No description provided for @stockAdjustHelp.
  ///
  /// In en, this message translates to:
  /// **'Use a minus sign to reduce, for example -5'**
  String get stockAdjustHelp;

  /// No description provided for @stockReason.
  ///
  /// In en, this message translates to:
  /// **'Reason *'**
  String get stockReason;

  /// No description provided for @disposalDump.
  ///
  /// In en, this message translates to:
  /// **'Dump'**
  String get disposalDump;

  /// No description provided for @disposalScrap.
  ///
  /// In en, this message translates to:
  /// **'Scrap dealer'**
  String get disposalScrap;

  /// No description provided for @disposalLandfill.
  ///
  /// In en, this message translates to:
  /// **'Landfill'**
  String get disposalLandfill;

  /// No description provided for @stockSetMinimum.
  ///
  /// In en, this message translates to:
  /// **'Set minimum'**
  String get stockSetMinimum;

  /// No description provided for @stockSetMinimumFor.
  ///
  /// In en, this message translates to:
  /// **'Minimum for {item}'**
  String stockSetMinimumFor(String item);

  /// No description provided for @stockMinimum.
  ///
  /// In en, this message translates to:
  /// **'Minimum'**
  String get stockMinimum;

  /// No description provided for @stockMinimumHelp.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to remove the minimum'**
  String get stockMinimumHelp;

  /// No description provided for @stockTransfer.
  ///
  /// In en, this message translates to:
  /// **'Transfer'**
  String get stockTransfer;

  /// No description provided for @stockTransferTo.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get stockTransferTo;

  /// No description provided for @stockTransfers.
  ///
  /// In en, this message translates to:
  /// **'Transfers'**
  String get stockTransfers;

  /// No description provided for @stockReceived.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get stockReceived;

  /// No description provided for @stockSuggested.
  ///
  /// In en, this message translates to:
  /// **'Most ordered (last 90 days)'**
  String get stockSuggested;

  /// No description provided for @stockOrderCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 order} other{{count} orders}}'**
  String stockOrderCount(int count);

  /// No description provided for @stockTimelineTitle.
  ///
  /// In en, this message translates to:
  /// **'{item}: history'**
  String stockTimelineTitle(String item);

  /// No description provided for @ffeCatFurniture.
  ///
  /// In en, this message translates to:
  /// **'Furniture'**
  String get ffeCatFurniture;

  /// No description provided for @ffeCatFixture.
  ///
  /// In en, this message translates to:
  /// **'Fixture'**
  String get ffeCatFixture;

  /// No description provided for @ffeCatFinish.
  ///
  /// In en, this message translates to:
  /// **'Finish'**
  String get ffeCatFinish;

  /// No description provided for @ffeCatAppliance.
  ///
  /// In en, this message translates to:
  /// **'Appliance'**
  String get ffeCatAppliance;

  /// No description provided for @ffeCatSoftFurnishing.
  ///
  /// In en, this message translates to:
  /// **'Soft furnishing'**
  String get ffeCatSoftFurnishing;

  /// No description provided for @ffeCatLighting.
  ///
  /// In en, this message translates to:
  /// **'Lighting'**
  String get ffeCatLighting;

  /// No description provided for @ffeCatSanitaryware.
  ///
  /// In en, this message translates to:
  /// **'Sanitaryware'**
  String get ffeCatSanitaryware;

  /// No description provided for @ffeSupplyInHouse.
  ///
  /// In en, this message translates to:
  /// **'Made in-house'**
  String get ffeSupplyInHouse;

  /// No description provided for @ffeSupplyBought.
  ///
  /// In en, this message translates to:
  /// **'Bought'**
  String get ffeSupplyBought;

  /// No description provided for @ffeSupplyClient.
  ///
  /// In en, this message translates to:
  /// **'Client supplied'**
  String get ffeSupplyClient;

  /// No description provided for @ffeStatusSpecified.
  ///
  /// In en, this message translates to:
  /// **'Specified'**
  String get ffeStatusSpecified;

  /// No description provided for @ffeStatusAwaitingApproval.
  ///
  /// In en, this message translates to:
  /// **'Awaiting Approval'**
  String get ffeStatusAwaitingApproval;

  /// No description provided for @ffeStatusApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get ffeStatusApproved;

  /// No description provided for @ffeStatusOrdered.
  ///
  /// In en, this message translates to:
  /// **'Ordered'**
  String get ffeStatusOrdered;

  /// No description provided for @ffeStatusDelivered.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get ffeStatusDelivered;

  /// No description provided for @ffeStatusInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get ffeStatusInstalled;

  /// No description provided for @ffeColRoom.
  ///
  /// In en, this message translates to:
  /// **'Room'**
  String get ffeColRoom;

  /// No description provided for @ffeColItem.
  ///
  /// In en, this message translates to:
  /// **'Item'**
  String get ffeColItem;

  /// No description provided for @ffeColCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get ffeColCategory;

  /// No description provided for @ffeColSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get ffeColSize;

  /// No description provided for @ffeColMaterial.
  ///
  /// In en, this message translates to:
  /// **'Material'**
  String get ffeColMaterial;

  /// No description provided for @ffeColFinish.
  ///
  /// In en, this message translates to:
  /// **'Finish'**
  String get ffeColFinish;

  /// No description provided for @ffeColColour.
  ///
  /// In en, this message translates to:
  /// **'Colour/Shade'**
  String get ffeColColour;

  /// No description provided for @ffeColBrand.
  ///
  /// In en, this message translates to:
  /// **'Brand'**
  String get ffeColBrand;

  /// No description provided for @ffeColModel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get ffeColModel;

  /// No description provided for @ffeColQty.
  ///
  /// In en, this message translates to:
  /// **'Qty'**
  String get ffeColQty;

  /// No description provided for @ffeColUnit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get ffeColUnit;

  /// No description provided for @ffeColSupply.
  ///
  /// In en, this message translates to:
  /// **'Supply'**
  String get ffeColSupply;

  /// No description provided for @ffeColVendor.
  ///
  /// In en, this message translates to:
  /// **'Vendor'**
  String get ffeColVendor;

  /// No description provided for @ffeColBudgetRate.
  ///
  /// In en, this message translates to:
  /// **'Budget rate'**
  String get ffeColBudgetRate;

  /// No description provided for @ffeColActualRate.
  ///
  /// In en, this message translates to:
  /// **'Actual rate'**
  String get ffeColActualRate;

  /// No description provided for @ffeColStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get ffeColStatus;

  /// No description provided for @ffeColSpec.
  ///
  /// In en, this message translates to:
  /// **'Specification'**
  String get ffeColSpec;

  /// No description provided for @ffeColBudgetTotal.
  ///
  /// In en, this message translates to:
  /// **'Budget'**
  String get ffeColBudgetTotal;

  /// No description provided for @ffePdfTitle.
  ///
  /// In en, this message translates to:
  /// **'{project} · FF&E schedule'**
  String ffePdfTitle(String project);

  /// No description provided for @ffePdfTitleRoom.
  ///
  /// In en, this message translates to:
  /// **'{project} · FF&E schedule · {room}'**
  String ffePdfTitleRoom(String project, String room);

  /// No description provided for @ffeBudgetShort.
  ///
  /// In en, this message translates to:
  /// **'Budget {amount}'**
  String ffeBudgetShort(String amount);

  /// No description provided for @ffeActualShort.
  ///
  /// In en, this message translates to:
  /// **'Actual {amount}'**
  String ffeActualShort(String amount);

  /// No description provided for @ffeBudgetTotal.
  ///
  /// In en, this message translates to:
  /// **'Total budget {amount}'**
  String ffeBudgetTotal(String amount);

  /// No description provided for @ffeRoomSummary.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}} · Budget {budget}'**
  String ffeRoomSummary(int count, String budget);

  /// No description provided for @ffeAdd.
  ///
  /// In en, this message translates to:
  /// **'Add item'**
  String get ffeAdd;

  /// No description provided for @ffeEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit item'**
  String get ffeEdit;

  /// No description provided for @ffeAddImage.
  ///
  /// In en, this message translates to:
  /// **'Add reference image'**
  String get ffeAddImage;

  /// No description provided for @ffeReplaceImage.
  ///
  /// In en, this message translates to:
  /// **'Replace image'**
  String get ffeReplaceImage;

  /// No description provided for @ffeLinkedActivities.
  ///
  /// In en, this message translates to:
  /// **'Linked activities'**
  String get ffeLinkedActivities;

  /// No description provided for @ffeSelectToOrder.
  ///
  /// In en, this message translates to:
  /// **'Select to order'**
  String get ffeSelectToOrder;

  /// No description provided for @ffeSelectHelp.
  ///
  /// In en, this message translates to:
  /// **'Tick approved bought items to order them in one request.'**
  String get ffeSelectHelp;

  /// No description provided for @ffeOrderSelected.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Order selected} other{Order selected ({count})}}'**
  String ffeOrderSelected(int count);

  /// No description provided for @ffeOrdered.
  ///
  /// In en, this message translates to:
  /// **'Draft {number} created'**
  String ffeOrdered(String number);

  /// No description provided for @ffeExportExcel.
  ///
  /// In en, this message translates to:
  /// **'Export Excel'**
  String get ffeExportExcel;

  /// No description provided for @ffePdf.
  ///
  /// In en, this message translates to:
  /// **'PDF'**
  String get ffePdf;

  /// No description provided for @ffePdfWhole.
  ///
  /// In en, this message translates to:
  /// **'Whole project'**
  String get ffePdfWhole;

  /// No description provided for @ffePdfRoom.
  ///
  /// In en, this message translates to:
  /// **'Room: {room}'**
  String ffePdfRoom(String room);

  /// No description provided for @ffeSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Budget vs actual'**
  String get ffeSummaryTitle;

  /// No description provided for @ffeEmpty.
  ///
  /// In en, this message translates to:
  /// **'No FF&E items yet. Add one or import a spreadsheet.'**
  String get ffeEmpty;

  /// No description provided for @ffeNoMatch.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches these filters.'**
  String get ffeNoMatch;

  /// No description provided for @ffeDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String ffeDeleteTitle(String name);

  /// No description provided for @ffeMarkAs.
  ///
  /// In en, this message translates to:
  /// **'Mark {status}'**
  String ffeMarkAs(String status);

  /// No description provided for @tabFfe.
  ///
  /// In en, this message translates to:
  /// **'FF&E'**
  String get tabFfe;

  /// No description provided for @materialsTabSuppliers.
  ///
  /// In en, this message translates to:
  /// **'Stores & Vendors'**
  String get materialsTabSuppliers;

  /// No description provided for @projectSiteStock.
  ///
  /// In en, this message translates to:
  /// **'Site stock'**
  String get projectSiteStock;

  /// No description provided for @storesTitle.
  ///
  /// In en, this message translates to:
  /// **'Stores'**
  String get storesTitle;

  /// No description provided for @storeAdd.
  ///
  /// In en, this message translates to:
  /// **'Add store'**
  String get storeAdd;

  /// No description provided for @storeEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit store'**
  String get storeEdit;

  /// No description provided for @storesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No stores yet.'**
  String get storesEmpty;

  /// No description provided for @storeName.
  ///
  /// In en, this message translates to:
  /// **'Store name'**
  String get storeName;

  /// No description provided for @storeAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get storeAddress;

  /// No description provided for @storeUseLocation.
  ///
  /// In en, this message translates to:
  /// **'Use my location'**
  String get storeUseLocation;

  /// No description provided for @storeRadiusLabel.
  ///
  /// In en, this message translates to:
  /// **'Check-in radius'**
  String get storeRadiusLabel;

  /// No description provided for @storeRadius.
  ///
  /// In en, this message translates to:
  /// **'{metres} m radius'**
  String storeRadius(int metres);

  /// No description provided for @storeActive.
  ///
  /// In en, this message translates to:
  /// **'In use'**
  String get storeActive;

  /// No description provided for @storeInactive.
  ///
  /// In en, this message translates to:
  /// **'Not in use'**
  String get storeInactive;

  /// No description provided for @vendorsTitle.
  ///
  /// In en, this message translates to:
  /// **'Vendors'**
  String get vendorsTitle;

  /// No description provided for @vendorsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No vendor balances.'**
  String get vendorsEmpty;

  /// No description provided for @vendorEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit vendor'**
  String get vendorEdit;

  /// No description provided for @vendorPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get vendorPhone;

  /// No description provided for @vendorGstin.
  ///
  /// In en, this message translates to:
  /// **'GSTIN'**
  String get vendorGstin;

  /// No description provided for @homeMaterialsTileBody.
  ///
  /// In en, this message translates to:
  /// **'Requests, stock and the catalogue'**
  String get homeMaterialsTileBody;

  /// No description provided for @homeApprovalsWaiting.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 request waiting for approval} other{{count} requests waiting for approval}}'**
  String homeApprovalsWaiting(int count);

  /// No description provided for @homeApprovalsOldest.
  ///
  /// In en, this message translates to:
  /// **'oldest {days} days'**
  String homeApprovalsOldest(int days);

  /// No description provided for @homeStockWatch.
  ///
  /// In en, this message translates to:
  /// **'Stock watch'**
  String get homeStockWatch;

  /// No description provided for @homeOpenStock.
  ///
  /// In en, this message translates to:
  /// **'Open stock'**
  String get homeOpenStock;

  /// No description provided for @ffeRoomCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String ffeRoomCount(int count);

  /// No description provided for @stockAddItem.
  ///
  /// In en, this message translates to:
  /// **'Add item'**
  String get stockAddItem;

  /// No description provided for @stockAddItemPick.
  ///
  /// In en, this message translates to:
  /// **'Catalogue item'**
  String get stockAddItemPick;

  /// No description provided for @stockAddStock.
  ///
  /// In en, this message translates to:
  /// **'Add stock'**
  String get stockAddStock;

  /// No description provided for @errorPeriodSettled.
  ///
  /// In en, this message translates to:
  /// **'That date is in a settled period and is locked.'**
  String get errorPeriodSettled;

  /// No description provided for @errorAdvanceLimit.
  ///
  /// In en, this message translates to:
  /// **'That would take the advance over this person\'s limit.'**
  String get errorAdvanceLimit;

  /// No description provided for @errorAlreadyPunchedIn.
  ///
  /// In en, this message translates to:
  /// **'You\'re already punched in.'**
  String get errorAlreadyPunchedIn;

  /// No description provided for @errorNotPunchedIn.
  ///
  /// In en, this message translates to:
  /// **'Punch in first.'**
  String get errorNotPunchedIn;

  /// No description provided for @errorInvalidTime.
  ///
  /// In en, this message translates to:
  /// **'Check the phone\'s date and time.'**
  String get errorInvalidTime;

  /// No description provided for @navLabour.
  ///
  /// In en, this message translates to:
  /// **'Labour'**
  String get navLabour;

  /// No description provided for @myAttendanceTitle.
  ///
  /// In en, this message translates to:
  /// **'My attendance'**
  String get myAttendanceTitle;

  /// No description provided for @myNotLinked.
  ///
  /// In en, this message translates to:
  /// **'Your login isn\'t linked to a worker or contractor record yet. Ask your office.'**
  String get myNotLinked;

  /// No description provided for @myEarned.
  ///
  /// In en, this message translates to:
  /// **'Earned'**
  String get myEarned;

  /// No description provided for @myPaid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get myPaid;

  /// No description provided for @myInProcess.
  ///
  /// In en, this message translates to:
  /// **'In process'**
  String get myInProcess;

  /// No description provided for @myAdvance.
  ///
  /// In en, this message translates to:
  /// **'Advance'**
  String get myAdvance;

  /// No description provided for @punchIn.
  ///
  /// In en, this message translates to:
  /// **'Punch in'**
  String get punchIn;

  /// No description provided for @punchOut.
  ///
  /// In en, this message translates to:
  /// **'Punch out'**
  String get punchOut;

  /// No description provided for @punchProject.
  ///
  /// In en, this message translates to:
  /// **'Site'**
  String get punchProject;

  /// No description provided for @punchLocating.
  ///
  /// In en, this message translates to:
  /// **'Getting your location…'**
  String get punchLocating;

  /// No description provided for @punchNoFix.
  ///
  /// In en, this message translates to:
  /// **'No location fix. The punch will be marked.'**
  String get punchNoFix;

  /// No description provided for @punchOffSite.
  ///
  /// In en, this message translates to:
  /// **'You\'re {distance} m from the site.'**
  String punchOffSite(int distance);

  /// No description provided for @punchAnywayIn.
  ///
  /// In en, this message translates to:
  /// **'Punch anyway ({seconds})'**
  String punchAnywayIn(int seconds);

  /// No description provided for @punchAnyway.
  ///
  /// In en, this message translates to:
  /// **'Punch anyway'**
  String get punchAnyway;

  /// No description provided for @punchSelfie.
  ///
  /// In en, this message translates to:
  /// **'Take a selfie *'**
  String get punchSelfie;

  /// No description provided for @punchWorkPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo of the work *'**
  String get punchWorkPhoto;

  /// No description provided for @punchHeadcount.
  ///
  /// In en, this message translates to:
  /// **'How many workers came? *'**
  String get punchHeadcount;

  /// No description provided for @punchPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting to sync: {count}'**
  String punchPending(int count);

  /// No description provided for @punchFailed.
  ///
  /// In en, this message translates to:
  /// **'Not saved: {reason}'**
  String punchFailed(String reason);

  /// No description provided for @punchedInSince.
  ///
  /// In en, this message translates to:
  /// **'Punched in at {time}'**
  String punchedInSince(String time);

  /// No description provided for @dayPresent.
  ///
  /// In en, this message translates to:
  /// **'Present'**
  String get dayPresent;

  /// No description provided for @dayHalf.
  ///
  /// In en, this message translates to:
  /// **'Half day'**
  String get dayHalf;

  /// No description provided for @dayPresent15.
  ///
  /// In en, this message translates to:
  /// **'1.5× day'**
  String get dayPresent15;

  /// No description provided for @dayPresent2.
  ///
  /// In en, this message translates to:
  /// **'2× day'**
  String get dayPresent2;

  /// No description provided for @dayPresentOt.
  ///
  /// In en, this message translates to:
  /// **'Present + OT'**
  String get dayPresentOt;

  /// No description provided for @dayPaidLeave.
  ///
  /// In en, this message translates to:
  /// **'Paid leave'**
  String get dayPaidLeave;

  /// No description provided for @dayWeekOff.
  ///
  /// In en, this message translates to:
  /// **'Week off'**
  String get dayWeekOff;

  /// No description provided for @dayHoliday.
  ///
  /// In en, this message translates to:
  /// **'Holiday'**
  String get dayHoliday;

  /// No description provided for @dayAbsent.
  ///
  /// In en, this message translates to:
  /// **'Absent'**
  String get dayAbsent;

  /// No description provided for @dayMissedPunchOut.
  ///
  /// In en, this message translates to:
  /// **'Missed punch-out'**
  String get dayMissedPunchOut;

  /// No description provided for @payModeBank.
  ///
  /// In en, this message translates to:
  /// **'Bank'**
  String get payModeBank;

  /// No description provided for @payModeUpi.
  ///
  /// In en, this message translates to:
  /// **'UPI'**
  String get payModeUpi;

  /// No description provided for @payModeCash.
  ///
  /// In en, this message translates to:
  /// **'Cash'**
  String get payModeCash;

  /// No description provided for @payModeCheque.
  ///
  /// In en, this message translates to:
  /// **'Cheque'**
  String get payModeCheque;

  /// No description provided for @payStatusRequested.
  ///
  /// In en, this message translates to:
  /// **'Requested'**
  String get payStatusRequested;

  /// No description provided for @payStatusPending.
  ///
  /// In en, this message translates to:
  /// **'To pay'**
  String get payStatusPending;

  /// No description provided for @payStatusPendingVerification.
  ///
  /// In en, this message translates to:
  /// **'Paid – to confirm'**
  String get payStatusPendingVerification;

  /// No description provided for @payStatusConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get payStatusConfirmed;

  /// No description provided for @payStatusRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get payStatusRejected;

  /// No description provided for @labourTabToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get labourTabToday;

  /// No description provided for @labourTabPlan.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get labourTabPlan;

  /// No description provided for @labourTabPeople.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get labourTabPeople;

  /// No description provided for @labourTabPayments.
  ///
  /// In en, this message translates to:
  /// **'Payments'**
  String get labourTabPayments;

  /// No description provided for @labourTabSalary.
  ///
  /// In en, this message translates to:
  /// **'Salary'**
  String get labourTabSalary;

  /// No description provided for @boardEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nobody has punched in or been planned here.'**
  String get boardEmpty;

  /// No description provided for @boardPlanned.
  ///
  /// In en, this message translates to:
  /// **'Planned'**
  String get boardPlanned;

  /// No description provided for @boardCrew.
  ///
  /// In en, this message translates to:
  /// **'crew'**
  String get boardCrew;

  /// No description provided for @boardOffSite.
  ///
  /// In en, this message translates to:
  /// **'Off-site {distance} m'**
  String boardOffSite(int distance);

  /// No description provided for @boardWrongSite.
  ///
  /// In en, this message translates to:
  /// **'Wrong site'**
  String get boardWrongSite;

  /// No description provided for @boardNoFix.
  ///
  /// In en, this message translates to:
  /// **'No location'**
  String get boardNoFix;

  /// No description provided for @boardHeadcount.
  ///
  /// In en, this message translates to:
  /// **'{count} people'**
  String boardHeadcount(int count);

  /// No description provided for @boardHeadcountConfirmed.
  ///
  /// In en, this message translates to:
  /// **'{count} people · confirmed {confirmed}'**
  String boardHeadcountConfirmed(int count, int confirmed);

  /// No description provided for @boardConfirmHeadcount.
  ///
  /// In en, this message translates to:
  /// **'Confirm headcount'**
  String get boardConfirmHeadcount;

  /// No description provided for @boardFlagged.
  ///
  /// In en, this message translates to:
  /// **'Flagged'**
  String get boardFlagged;

  /// No description provided for @boardOtPending.
  ///
  /// In en, this message translates to:
  /// **'OT {hours} h · not added'**
  String boardOtPending(double hours);

  /// No description provided for @boardOtApproved.
  ///
  /// In en, this message translates to:
  /// **'OT {hours} h'**
  String boardOtApproved(double hours);

  /// No description provided for @boardCorrect.
  ///
  /// In en, this message translates to:
  /// **'Correct'**
  String get boardCorrect;

  /// No description provided for @boardCorrectTitle.
  ///
  /// In en, this message translates to:
  /// **'Correct {name}'**
  String boardCorrectTitle(String name);

  /// No description provided for @boardOtHours.
  ///
  /// In en, this message translates to:
  /// **'OT hours'**
  String get boardOtHours;

  /// No description provided for @boardApproveOt.
  ///
  /// In en, this message translates to:
  /// **'Approve OT'**
  String get boardApproveOt;

  /// No description provided for @boardClearFlag.
  ///
  /// In en, this message translates to:
  /// **'Clear flag'**
  String get boardClearFlag;

  /// No description provided for @boardMarkCrew.
  ///
  /// In en, this message translates to:
  /// **'Mark crew'**
  String get boardMarkCrew;

  /// No description provided for @boardGroupPhoto.
  ///
  /// In en, this message translates to:
  /// **'Group photo *'**
  String get boardGroupPhoto;

  /// No description provided for @boardMarkCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Mark} =1{Mark 1 person} other{Mark {count} people}}'**
  String boardMarkCount(int count);

  /// No description provided for @planConflict.
  ///
  /// In en, this message translates to:
  /// **'{name} is booked at {places}'**
  String planConflict(String name, String places);

  /// No description provided for @planAnd.
  ///
  /// In en, this message translates to:
  /// **'and'**
  String get planAnd;

  /// No description provided for @planEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nobody planned here yet.'**
  String get planEmpty;

  /// No description provided for @planChowk.
  ///
  /// In en, this message translates to:
  /// **'{trade} × {count}'**
  String planChowk(String trade, int count);

  /// No description provided for @planEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit plan'**
  String get planEdit;

  /// No description provided for @planContractor.
  ///
  /// In en, this message translates to:
  /// **'Contractor'**
  String get planContractor;

  /// No description provided for @planChowkTrade.
  ///
  /// In en, this message translates to:
  /// **'Chowk labour trade'**
  String get planChowkTrade;

  /// No description provided for @planChowkCount.
  ///
  /// In en, this message translates to:
  /// **'Count'**
  String get planChowkCount;

  /// No description provided for @planAddChowk.
  ///
  /// In en, this message translates to:
  /// **'Add chowk labour'**
  String get planAddChowk;

  /// No description provided for @peopleSearch.
  ///
  /// In en, this message translates to:
  /// **'Search people or trade'**
  String get peopleSearch;

  /// No description provided for @peopleAddWorker.
  ///
  /// In en, this message translates to:
  /// **'Add worker'**
  String get peopleAddWorker;

  /// No description provided for @peopleEditWorker.
  ///
  /// In en, this message translates to:
  /// **'Edit worker'**
  String get peopleEditWorker;

  /// No description provided for @peopleAddContractor.
  ///
  /// In en, this message translates to:
  /// **'Add contractor'**
  String get peopleAddContractor;

  /// No description provided for @peopleEmpty.
  ///
  /// In en, this message translates to:
  /// **'No workers or contractors yet.'**
  String get peopleEmpty;

  /// No description provided for @peopleDaily.
  ///
  /// In en, this message translates to:
  /// **'{amount}/day'**
  String peopleDaily(String amount);

  /// No description provided for @peopleMonthly.
  ///
  /// In en, this message translates to:
  /// **'{amount}/month'**
  String peopleMonthly(String amount);

  /// No description provided for @peopleTrade.
  ///
  /// In en, this message translates to:
  /// **'Trade'**
  String get peopleTrade;

  /// No description provided for @peopleDailyWage.
  ///
  /// In en, this message translates to:
  /// **'Daily wage'**
  String get peopleDailyWage;

  /// No description provided for @peopleMonthlySalary.
  ///
  /// In en, this message translates to:
  /// **'Monthly salary'**
  String get peopleMonthlySalary;

  /// No description provided for @peopleOtRate.
  ///
  /// In en, this message translates to:
  /// **'OT rate per hour'**
  String get peopleOtRate;

  /// No description provided for @peopleAllowances.
  ///
  /// In en, this message translates to:
  /// **'Allowances per month'**
  String get peopleAllowances;

  /// No description provided for @peopleDeductions.
  ///
  /// In en, this message translates to:
  /// **'Deductions per month'**
  String get peopleDeductions;

  /// No description provided for @peopleMaxAdvance.
  ///
  /// In en, this message translates to:
  /// **'Maximum advance'**
  String get peopleMaxAdvance;

  /// No description provided for @peopleWeeklyOff.
  ///
  /// In en, this message translates to:
  /// **'Weekly off'**
  String get peopleWeeklyOff;

  /// No description provided for @peopleLogin.
  ///
  /// In en, this message translates to:
  /// **'Login (for self punching)'**
  String get peopleLogin;

  /// No description provided for @peopleNoLogin.
  ///
  /// In en, this message translates to:
  /// **'No login – marked by the site'**
  String get peopleNoLogin;

  /// No description provided for @peoplePay.
  ///
  /// In en, this message translates to:
  /// **'Pay / advance'**
  String get peoplePay;

  /// No description provided for @peopleSettle.
  ///
  /// In en, this message translates to:
  /// **'Settle up to…'**
  String get peopleSettle;

  /// No description provided for @wdSun.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get wdSun;

  /// No description provided for @wdMon.
  ///
  /// In en, this message translates to:
  /// **'Mon'**
  String get wdMon;

  /// No description provided for @wdTue.
  ///
  /// In en, this message translates to:
  /// **'Tue'**
  String get wdTue;

  /// No description provided for @wdWed.
  ///
  /// In en, this message translates to:
  /// **'Wed'**
  String get wdWed;

  /// No description provided for @wdThu.
  ///
  /// In en, this message translates to:
  /// **'Thu'**
  String get wdThu;

  /// No description provided for @wdFri.
  ///
  /// In en, this message translates to:
  /// **'Fri'**
  String get wdFri;

  /// No description provided for @wdSat.
  ///
  /// In en, this message translates to:
  /// **'Sat'**
  String get wdSat;

  /// No description provided for @payKindWage.
  ///
  /// In en, this message translates to:
  /// **'Wage'**
  String get payKindWage;

  /// No description provided for @payKindAdvance.
  ///
  /// In en, this message translates to:
  /// **'Advance'**
  String get payKindAdvance;

  /// No description provided for @payAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get payAmount;

  /// No description provided for @payReference.
  ///
  /// In en, this message translates to:
  /// **'Reference (UTR, cheque no.)'**
  String get payReference;

  /// No description provided for @payMarkPaid.
  ///
  /// In en, this message translates to:
  /// **'Mark paid'**
  String get payMarkPaid;

  /// No description provided for @payConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get payConfirm;

  /// No description provided for @payFilterToPay.
  ///
  /// In en, this message translates to:
  /// **'To pay'**
  String get payFilterToPay;

  /// No description provided for @payFilterToConfirm.
  ///
  /// In en, this message translates to:
  /// **'To confirm'**
  String get payFilterToConfirm;

  /// No description provided for @payEmpty.
  ///
  /// In en, this message translates to:
  /// **'No payments here.'**
  String get payEmpty;

  /// No description provided for @payStageRunning.
  ///
  /// In en, this message translates to:
  /// **'Running bill'**
  String get payStageRunning;

  /// No description provided for @payStageFinal.
  ///
  /// In en, this message translates to:
  /// **'Final bill'**
  String get payStageFinal;

  /// No description provided for @settleUpTo.
  ///
  /// In en, this message translates to:
  /// **'Settle up to'**
  String get settleUpTo;

  /// No description provided for @settleWriteOff.
  ///
  /// In en, this message translates to:
  /// **'Write off the balance'**
  String get settleWriteOff;

  /// No description provided for @settleHelp.
  ///
  /// In en, this message translates to:
  /// **'Days and payments up to this date are locked. The balance carries forward unless written off.'**
  String get settleHelp;

  /// No description provided for @chowkAdd.
  ///
  /// In en, this message translates to:
  /// **'Add chowk labour'**
  String get chowkAdd;

  /// No description provided for @chowkRate.
  ///
  /// In en, this message translates to:
  /// **'Rate per person per day (₹)'**
  String get chowkRate;

  /// No description provided for @chowkDays.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get chowkDays;

  /// No description provided for @navMyAttendance.
  ///
  /// In en, this message translates to:
  /// **'Attendance'**
  String get navMyAttendance;

  /// No description provided for @salaryGenerate.
  ///
  /// In en, this message translates to:
  /// **'Generate sheet'**
  String get salaryGenerate;

  /// No description provided for @salaryRegenerate.
  ///
  /// In en, this message translates to:
  /// **'Regenerate'**
  String get salaryRegenerate;

  /// No description provided for @salaryMarkPaid.
  ///
  /// In en, this message translates to:
  /// **'Mark paid'**
  String get salaryMarkPaid;

  /// No description provided for @salaryStatus.
  ///
  /// In en, this message translates to:
  /// **'{status, select, draft{Draft} approved{Approved} paid{Paid} other{{status}}}'**
  String salaryStatus(String status);

  /// No description provided for @salaryNone.
  ///
  /// In en, this message translates to:
  /// **'No sheet for this month yet.'**
  String get salaryNone;

  /// No description provided for @salaryUnits.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get salaryUnits;

  /// No description provided for @salaryGross.
  ///
  /// In en, this message translates to:
  /// **'Gross'**
  String get salaryGross;

  /// No description provided for @salaryOt.
  ///
  /// In en, this message translates to:
  /// **'OT'**
  String get salaryOt;

  /// No description provided for @salaryAdvance.
  ///
  /// In en, this message translates to:
  /// **'Advance recovered'**
  String get salaryAdvance;

  /// No description provided for @salaryPaidInMonth.
  ///
  /// In en, this message translates to:
  /// **'Already paid'**
  String get salaryPaidInMonth;

  /// No description provided for @salaryNet.
  ///
  /// In en, this message translates to:
  /// **'Net'**
  String get salaryNet;

  /// No description provided for @salaryPayslip.
  ///
  /// In en, this message translates to:
  /// **'Payslip'**
  String get salaryPayslip;

  /// No description provided for @salaryTotal.
  ///
  /// In en, this message translates to:
  /// **'Total net {amount}'**
  String salaryTotal(String amount);

  /// No description provided for @pdfPayslipTitle.
  ///
  /// In en, this message translates to:
  /// **'Payslip · {name} · {month}'**
  String pdfPayslipTitle(String name, String month);

  /// No description provided for @pdfReportTitle.
  ///
  /// In en, this message translates to:
  /// **'Attendance · {name} · {month}'**
  String pdfReportTitle(String name, String month);

  /// No description provided for @pdfLedgerTitle.
  ///
  /// In en, this message translates to:
  /// **'Ledger · {name}'**
  String pdfLedgerTitle(String name);

  /// No description provided for @pdfBalance.
  ///
  /// In en, this message translates to:
  /// **'Balance'**
  String get pdfBalance;

  /// No description provided for @homeOffSite.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 off-site punch today} other{{count} off-site punches today}}'**
  String homeOffSite(int count);

  /// No description provided for @homeMissed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 missed punch-out} other{{count} missed punch-outs}}'**
  String homeMissed(int count);

  /// No description provided for @homeDoubleBookings.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 double booking tomorrow} other{{count} double bookings tomorrow}}'**
  String homeDoubleBookings(int count);

  /// No description provided for @punchQueueFull.
  ///
  /// In en, this message translates to:
  /// **'Too many punches are waiting to sync. Get a signal, then try again.'**
  String get punchQueueFull;

  /// No description provided for @punchNotSaved.
  ///
  /// In en, this message translates to:
  /// **'The punch couldn\'t be saved on this phone. Try again.'**
  String get punchNotSaved;

  /// No description provided for @payVoid.
  ///
  /// In en, this message translates to:
  /// **'Void'**
  String get payVoid;

  /// No description provided for @payVoidTitle.
  ///
  /// In en, this message translates to:
  /// **'Void this payment?'**
  String get payVoidTitle;

  /// No description provided for @peopleLedgerPdf.
  ///
  /// In en, this message translates to:
  /// **'Ledger PDF'**
  String get peopleLedgerPdf;

  /// No description provided for @peopleReportPdf.
  ///
  /// In en, this message translates to:
  /// **'This month\'s attendance PDF'**
  String get peopleReportPdf;

  /// No description provided for @errorFirmProfileIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Add the firm\'s GSTIN, state and address in Firm settings first.'**
  String get errorFirmProfileIncomplete;

  /// No description provided for @errorInvoiceLocked.
  ///
  /// In en, this message translates to:
  /// **'An issued invoice can\'t be edited. Cancel it or raise a credit note.'**
  String get errorInvoiceLocked;

  /// No description provided for @errorOverAllocated.
  ///
  /// In en, this message translates to:
  /// **'That is more than what\'s due.'**
  String get errorOverAllocated;

  /// No description provided for @errorDuplicateBill.
  ///
  /// In en, this message translates to:
  /// **'This vendor\'s bill number is already entered.'**
  String get errorDuplicateBill;

  /// No description provided for @ledgerColDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get ledgerColDate;

  /// No description provided for @ledgerColRef.
  ///
  /// In en, this message translates to:
  /// **'Ref'**
  String get ledgerColRef;

  /// No description provided for @ledgerColDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get ledgerColDescription;

  /// No description provided for @ledgerColDebit.
  ///
  /// In en, this message translates to:
  /// **'Debit'**
  String get ledgerColDebit;

  /// No description provided for @ledgerColCredit.
  ///
  /// In en, this message translates to:
  /// **'Credit'**
  String get ledgerColCredit;

  /// No description provided for @ledgerColBalance.
  ///
  /// In en, this message translates to:
  /// **'Balance'**
  String get ledgerColBalance;

  /// No description provided for @invTaxInvoice.
  ///
  /// In en, this message translates to:
  /// **'Tax Invoice'**
  String get invTaxInvoice;

  /// No description provided for @invProforma.
  ///
  /// In en, this message translates to:
  /// **'Proforma Invoice'**
  String get invProforma;

  /// No description provided for @invCreditNote.
  ///
  /// In en, this message translates to:
  /// **'Credit Note'**
  String get invCreditNote;

  /// No description provided for @invReceipt.
  ///
  /// In en, this message translates to:
  /// **'Receipt'**
  String get invReceipt;

  /// No description provided for @invNumber.
  ///
  /// In en, this message translates to:
  /// **'No.'**
  String get invNumber;

  /// No description provided for @invDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get invDate;

  /// No description provided for @invDueDate.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get invDueDate;

  /// No description provided for @invBillTo.
  ///
  /// In en, this message translates to:
  /// **'Bill to'**
  String get invBillTo;

  /// No description provided for @invPlaceOfSupply.
  ///
  /// In en, this message translates to:
  /// **'Place of supply'**
  String get invPlaceOfSupply;

  /// No description provided for @invGstin.
  ///
  /// In en, this message translates to:
  /// **'GSTIN'**
  String get invGstin;

  /// No description provided for @invColItem.
  ///
  /// In en, this message translates to:
  /// **'Item'**
  String get invColItem;

  /// No description provided for @invColHsn.
  ///
  /// In en, this message translates to:
  /// **'HSN/SAC'**
  String get invColHsn;

  /// No description provided for @invColQty.
  ///
  /// In en, this message translates to:
  /// **'Qty'**
  String get invColQty;

  /// No description provided for @invColRate.
  ///
  /// In en, this message translates to:
  /// **'Rate'**
  String get invColRate;

  /// No description provided for @invColGst.
  ///
  /// In en, this message translates to:
  /// **'GST'**
  String get invColGst;

  /// No description provided for @invColAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get invColAmount;

  /// No description provided for @invTaxable.
  ///
  /// In en, this message translates to:
  /// **'Taxable value'**
  String get invTaxable;

  /// No description provided for @invCgst.
  ///
  /// In en, this message translates to:
  /// **'CGST'**
  String get invCgst;

  /// No description provided for @invSgst.
  ///
  /// In en, this message translates to:
  /// **'SGST'**
  String get invSgst;

  /// No description provided for @invIgst.
  ///
  /// In en, this message translates to:
  /// **'IGST'**
  String get invIgst;

  /// No description provided for @invRoundOff.
  ///
  /// In en, this message translates to:
  /// **'Round off'**
  String get invRoundOff;

  /// No description provided for @invTotal.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get invTotal;

  /// No description provided for @invAmountWords.
  ///
  /// In en, this message translates to:
  /// **'Amount in words'**
  String get invAmountWords;

  /// No description provided for @invBankDetails.
  ///
  /// In en, this message translates to:
  /// **'Bank details'**
  String get invBankDetails;

  /// No description provided for @invTerms.
  ///
  /// In en, this message translates to:
  /// **'Terms'**
  String get invTerms;

  /// No description provided for @invAgainst.
  ///
  /// In en, this message translates to:
  /// **'Against {number}'**
  String invAgainst(String number);

  /// No description provided for @invReceivedFrom.
  ///
  /// In en, this message translates to:
  /// **'Received from {name} the sum of {amount}'**
  String invReceivedFrom(String name, String amount);

  /// No description provided for @navMoney.
  ///
  /// In en, this message translates to:
  /// **'Money'**
  String get navMoney;

  /// No description provided for @moneyTabExpenses.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get moneyTabExpenses;

  /// No description provided for @moneyTabPurchases.
  ///
  /// In en, this message translates to:
  /// **'Purchases'**
  String get moneyTabPurchases;

  /// No description provided for @moneyTabVendors.
  ///
  /// In en, this message translates to:
  /// **'Vendors'**
  String get moneyTabVendors;

  /// No description provided for @moneyTabInvoices.
  ///
  /// In en, this message translates to:
  /// **'Invoices'**
  String get moneyTabInvoices;

  /// No description provided for @expFilterMine.
  ///
  /// In en, this message translates to:
  /// **'Mine'**
  String get expFilterMine;

  /// No description provided for @expFilterToApprove.
  ///
  /// In en, this message translates to:
  /// **'To approve'**
  String get expFilterToApprove;

  /// No description provided for @expFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get expFilterAll;

  /// No description provided for @expAdd.
  ///
  /// In en, this message translates to:
  /// **'Add expense'**
  String get expAdd;

  /// No description provided for @expEmpty.
  ///
  /// In en, this message translates to:
  /// **'No expenses yet.'**
  String get expEmpty;

  /// No description provided for @expPettyBalance.
  ///
  /// In en, this message translates to:
  /// **'Petty cash in hand: {amount}'**
  String expPettyBalance(String amount);

  /// No description provided for @expStatusSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Submitted'**
  String get expStatusSubmitted;

  /// No description provided for @expStatusApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get expStatusApproved;

  /// No description provided for @expStatusRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get expStatusRejected;

  /// No description provided for @expOverBudget.
  ///
  /// In en, this message translates to:
  /// **'Over budget'**
  String get expOverBudget;

  /// No description provided for @expOverCap.
  ///
  /// In en, this message translates to:
  /// **'Over cap'**
  String get expOverCap;

  /// No description provided for @expTitle.
  ///
  /// In en, this message translates to:
  /// **'Expense'**
  String get expTitle;

  /// No description provided for @expProject.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get expProject;

  /// No description provided for @expHead.
  ///
  /// In en, this message translates to:
  /// **'Cost head'**
  String get expHead;

  /// No description provided for @expAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount (₹)'**
  String get expAmount;

  /// No description provided for @expDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get expDate;

  /// No description provided for @expDescription.
  ///
  /// In en, this message translates to:
  /// **'What was it for?'**
  String get expDescription;

  /// No description provided for @expVendor.
  ///
  /// In en, this message translates to:
  /// **'Vendor (optional)'**
  String get expVendor;

  /// No description provided for @expNoVendor.
  ///
  /// In en, this message translates to:
  /// **'No vendor'**
  String get expNoVendor;

  /// No description provided for @expPetty.
  ///
  /// In en, this message translates to:
  /// **'Paid from petty cash'**
  String get expPetty;

  /// No description provided for @expPhotos.
  ///
  /// In en, this message translates to:
  /// **'Add slip photos'**
  String get expPhotos;

  /// No description provided for @expPhotoCount.
  ///
  /// In en, this message translates to:
  /// **'{count} photos'**
  String expPhotoCount(int count);

  /// No description provided for @expPhotoNeeded.
  ///
  /// In en, this message translates to:
  /// **'A petty-cash slip needs a photo.'**
  String get expPhotoNeeded;

  /// No description provided for @purSectionQueue.
  ///
  /// In en, this message translates to:
  /// **'Payment queue'**
  String get purSectionQueue;

  /// No description provided for @purSectionMissing.
  ///
  /// In en, this message translates to:
  /// **'GST bills missing'**
  String get purSectionMissing;

  /// No description provided for @purSectionOrders.
  ///
  /// In en, this message translates to:
  /// **'Orders'**
  String get purSectionOrders;

  /// No description provided for @purSectionPayments.
  ///
  /// In en, this message translates to:
  /// **'Vendor payments'**
  String get purSectionPayments;

  /// No description provided for @purFilterUnbilled.
  ///
  /// In en, this message translates to:
  /// **'Unbilled'**
  String get purFilterUnbilled;

  /// No description provided for @purFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get purFilterAll;

  /// No description provided for @purRecordBill.
  ///
  /// In en, this message translates to:
  /// **'Record bill'**
  String get purRecordBill;

  /// No description provided for @purAddBill.
  ///
  /// In en, this message translates to:
  /// **'Add bill'**
  String get purAddBill;

  /// No description provided for @purPay.
  ///
  /// In en, this message translates to:
  /// **'Pay'**
  String get purPay;

  /// No description provided for @purDue.
  ///
  /// In en, this message translates to:
  /// **'Due {date}'**
  String purDue(String date);

  /// No description provided for @purOverdue.
  ///
  /// In en, this message translates to:
  /// **'{days} days overdue'**
  String purOverdue(int days);

  /// No description provided for @purVariance.
  ///
  /// In en, this message translates to:
  /// **'Qty differs'**
  String get purVariance;

  /// No description provided for @purBilled.
  ///
  /// In en, this message translates to:
  /// **'Billed'**
  String get purBilled;

  /// No description provided for @purNothingToPay.
  ///
  /// In en, this message translates to:
  /// **'Nothing to pay.'**
  String get purNothingToPay;

  /// No description provided for @purNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing here.'**
  String get purNothing;

  /// No description provided for @purDeliveredOn.
  ///
  /// In en, this message translates to:
  /// **'Delivered {date}'**
  String purDeliveredOn(String date);

  /// No description provided for @billTitle.
  ///
  /// In en, this message translates to:
  /// **'Purchase bill'**
  String get billTitle;

  /// No description provided for @billNo.
  ///
  /// In en, this message translates to:
  /// **'Bill number'**
  String get billNo;

  /// No description provided for @billDate.
  ///
  /// In en, this message translates to:
  /// **'Bill date'**
  String get billDate;

  /// No description provided for @billTypeGst.
  ///
  /// In en, this message translates to:
  /// **'GST bill'**
  String get billTypeGst;

  /// No description provided for @billTypeNonGst.
  ///
  /// In en, this message translates to:
  /// **'Non-GST bill'**
  String get billTypeNonGst;

  /// No description provided for @billVendor.
  ///
  /// In en, this message translates to:
  /// **'Vendor'**
  String get billVendor;

  /// No description provided for @billLineDesc.
  ///
  /// In en, this message translates to:
  /// **'Item'**
  String get billLineDesc;

  /// No description provided for @billLineQty.
  ///
  /// In en, this message translates to:
  /// **'Qty'**
  String get billLineQty;

  /// No description provided for @billLineRate.
  ///
  /// In en, this message translates to:
  /// **'Rate (₹)'**
  String get billLineRate;

  /// No description provided for @billLineGst.
  ///
  /// In en, this message translates to:
  /// **'GST %'**
  String get billLineGst;

  /// No description provided for @billRateDiffers.
  ///
  /// In en, this message translates to:
  /// **'Rate differs from PO'**
  String get billRateDiffers;

  /// No description provided for @billAddLine.
  ///
  /// In en, this message translates to:
  /// **'Add line'**
  String get billAddLine;

  /// No description provided for @billTotal.
  ///
  /// In en, this message translates to:
  /// **'Total {amount}'**
  String billTotal(String amount);

  /// No description provided for @billPhotos.
  ///
  /// In en, this message translates to:
  /// **'Add bill photo'**
  String get billPhotos;

  /// No description provided for @payVendorTitle.
  ///
  /// In en, this message translates to:
  /// **'Pay vendor'**
  String get payVendorTitle;

  /// No description provided for @payAmountLabel.
  ///
  /// In en, this message translates to:
  /// **'Amount (₹)'**
  String get payAmountLabel;

  /// No description provided for @payAgainstBills.
  ///
  /// In en, this message translates to:
  /// **'Against bills'**
  String get payAgainstBills;

  /// No description provided for @payNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get payNoteLabel;

  /// No description provided for @payAdvanceRest.
  ///
  /// In en, this message translates to:
  /// **'{amount} goes as an advance'**
  String payAdvanceRest(String amount);

  /// No description provided for @payPaidOn.
  ///
  /// In en, this message translates to:
  /// **'Paid on'**
  String get payPaidOn;

  /// No description provided for @vendorsAdd.
  ///
  /// In en, this message translates to:
  /// **'Add vendor'**
  String get vendorsAdd;

  /// No description provided for @ageNotDue.
  ///
  /// In en, this message translates to:
  /// **'Not due'**
  String get ageNotDue;

  /// No description provided for @age1to30.
  ///
  /// In en, this message translates to:
  /// **'1–30'**
  String get age1to30;

  /// No description provided for @age31to60.
  ///
  /// In en, this message translates to:
  /// **'31–60'**
  String get age31to60;

  /// No description provided for @age61to90.
  ///
  /// In en, this message translates to:
  /// **'61–90'**
  String get age61to90;

  /// No description provided for @age90plus.
  ///
  /// In en, this message translates to:
  /// **'90+'**
  String get age90plus;

  /// No description provided for @ageAdvance.
  ///
  /// In en, this message translates to:
  /// **'Advance'**
  String get ageAdvance;

  /// No description provided for @ageOutstanding.
  ///
  /// In en, this message translates to:
  /// **'Outstanding'**
  String get ageOutstanding;

  /// No description provided for @vendorTitle.
  ///
  /// In en, this message translates to:
  /// **'Vendor'**
  String get vendorTitle;

  /// No description provided for @vendorContact.
  ///
  /// In en, this message translates to:
  /// **'Contact person'**
  String get vendorContact;

  /// No description provided for @vendorEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get vendorEmail;

  /// No description provided for @vendorAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get vendorAddress;

  /// No description provided for @vendorCredit.
  ///
  /// In en, this message translates to:
  /// **'Credit days'**
  String get vendorCredit;

  /// No description provided for @vendorRating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get vendorRating;

  /// No description provided for @vendorNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get vendorNotes;

  /// No description provided for @vendorBank.
  ///
  /// In en, this message translates to:
  /// **'Bank details'**
  String get vendorBank;

  /// No description provided for @vendorBankName.
  ///
  /// In en, this message translates to:
  /// **'Bank'**
  String get vendorBankName;

  /// No description provided for @vendorAccount.
  ///
  /// In en, this message translates to:
  /// **'Account number'**
  String get vendorAccount;

  /// No description provided for @vendorIfsc.
  ///
  /// In en, this message translates to:
  /// **'IFSC'**
  String get vendorIfsc;

  /// No description provided for @vendorUpi.
  ///
  /// In en, this message translates to:
  /// **'UPI ID'**
  String get vendorUpi;

  /// No description provided for @vendorLedger.
  ///
  /// In en, this message translates to:
  /// **'Ledger'**
  String get vendorLedger;

  /// No description provided for @vendorSettle.
  ///
  /// In en, this message translates to:
  /// **'Settle up to today'**
  String get vendorSettle;

  /// No description provided for @vendorSettled.
  ///
  /// In en, this message translates to:
  /// **'Settled.'**
  String get vendorSettled;

  /// No description provided for @ledgerTitle.
  ///
  /// In en, this message translates to:
  /// **'Ledger · {name}'**
  String ledgerTitle(String name);

  /// No description provided for @ledgerFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get ledgerFrom;

  /// No description provided for @ledgerTo.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get ledgerTo;

  /// No description provided for @ledgerPdf.
  ///
  /// In en, this message translates to:
  /// **'PDF'**
  String get ledgerPdf;

  /// No description provided for @ledgerExcel.
  ///
  /// In en, this message translates to:
  /// **'Excel'**
  String get ledgerExcel;

  /// No description provided for @ledgerEmpty.
  ///
  /// In en, this message translates to:
  /// **'No entries in this period.'**
  String get ledgerEmpty;

  /// No description provided for @billNoProject.
  ///
  /// In en, this message translates to:
  /// **'No project (store or office)'**
  String get billNoProject;

  /// No description provided for @vendorAddFile.
  ///
  /// In en, this message translates to:
  /// **'Add document'**
  String get vendorAddFile;

  /// No description provided for @tabMoney.
  ///
  /// In en, this message translates to:
  /// **'Money'**
  String get tabMoney;

  /// No description provided for @invoicesNew.
  ///
  /// In en, this message translates to:
  /// **'New invoice'**
  String get invoicesNew;

  /// No description provided for @invoicesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No invoices yet.'**
  String get invoicesEmpty;

  /// No description provided for @invFilterDraft.
  ///
  /// In en, this message translates to:
  /// **'Drafts'**
  String get invFilterDraft;

  /// No description provided for @invFilterIssued.
  ///
  /// In en, this message translates to:
  /// **'Issued'**
  String get invFilterIssued;

  /// No description provided for @invFilterUnpaid.
  ///
  /// In en, this message translates to:
  /// **'Unpaid'**
  String get invFilterUnpaid;

  /// No description provided for @invFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get invFilterAll;

  /// No description provided for @invStatusDraft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get invStatusDraft;

  /// No description provided for @invStatusIssued.
  ///
  /// In en, this message translates to:
  /// **'Issued'**
  String get invStatusIssued;

  /// No description provided for @invStatusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get invStatusCancelled;

  /// No description provided for @invClientName.
  ///
  /// In en, this message translates to:
  /// **'Client name'**
  String get invClientName;

  /// No description provided for @invClientGstin.
  ///
  /// In en, this message translates to:
  /// **'Client GSTIN'**
  String get invClientGstin;

  /// No description provided for @invClientAddress.
  ///
  /// In en, this message translates to:
  /// **'Client address'**
  String get invClientAddress;

  /// No description provided for @invNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get invNotes;

  /// No description provided for @invAddLine.
  ///
  /// In en, this message translates to:
  /// **'Add line'**
  String get invAddLine;

  /// No description provided for @invAddMilestone.
  ///
  /// In en, this message translates to:
  /// **'Add milestone'**
  String get invAddMilestone;

  /// No description provided for @invAddVariation.
  ///
  /// In en, this message translates to:
  /// **'Add approved variation'**
  String get invAddVariation;

  /// No description provided for @invSaveDraft.
  ///
  /// In en, this message translates to:
  /// **'Save draft'**
  String get invSaveDraft;

  /// No description provided for @invIssue.
  ///
  /// In en, this message translates to:
  /// **'Issue'**
  String get invIssue;

  /// No description provided for @invIssueConfirm.
  ///
  /// In en, this message translates to:
  /// **'Issue this invoice dated {date}? It can\'t be edited after.'**
  String invIssueConfirm(String date);

  /// No description provided for @invDeleteDraft.
  ///
  /// In en, this message translates to:
  /// **'Delete draft'**
  String get invDeleteDraft;

  /// No description provided for @invPdf.
  ///
  /// In en, this message translates to:
  /// **'PDF'**
  String get invPdf;

  /// No description provided for @invCopyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy public link'**
  String get invCopyLink;

  /// No description provided for @invLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied.'**
  String get invLinkCopied;

  /// No description provided for @invResetLink.
  ///
  /// In en, this message translates to:
  /// **'Reset link'**
  String get invResetLink;

  /// No description provided for @invCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel invoice'**
  String get invCancel;

  /// No description provided for @invCreditNoteNew.
  ///
  /// In en, this message translates to:
  /// **'Credit note'**
  String get invCreditNoteNew;

  /// No description provided for @invRecordReceipt.
  ///
  /// In en, this message translates to:
  /// **'Record receipt'**
  String get invRecordReceipt;

  /// No description provided for @invBalance.
  ///
  /// In en, this message translates to:
  /// **'Balance {amount}'**
  String invBalance(String amount);

  /// No description provided for @invCancelledBecause.
  ///
  /// In en, this message translates to:
  /// **'Cancelled: {reason}'**
  String invCancelledBecause(String reason);

  /// No description provided for @invPublicInvalid.
  ///
  /// In en, this message translates to:
  /// **'This invoice link is no longer valid.'**
  String get invPublicInvalid;

  /// No description provided for @invPublicDownload.
  ///
  /// In en, this message translates to:
  /// **'Download PDF'**
  String get invPublicDownload;

  /// No description provided for @invLineDesc.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get invLineDesc;

  /// No description provided for @invLineHsn.
  ///
  /// In en, this message translates to:
  /// **'HSN/SAC'**
  String get invLineHsn;

  /// No description provided for @invLineUnit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get invLineUnit;

  /// No description provided for @invRemoveLine.
  ///
  /// In en, this message translates to:
  /// **'Remove line'**
  String get invRemoveLine;

  /// No description provided for @receiptTitle.
  ///
  /// In en, this message translates to:
  /// **'Record receipt'**
  String get receiptTitle;

  /// No description provided for @receiptAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount received (₹)'**
  String get receiptAmount;

  /// No description provided for @receiptDate.
  ///
  /// In en, this message translates to:
  /// **'Received on'**
  String get receiptDate;

  /// No description provided for @receiptAgainst.
  ///
  /// In en, this message translates to:
  /// **'Against invoices'**
  String get receiptAgainst;

  /// No description provided for @receiptPdf.
  ///
  /// In en, this message translates to:
  /// **'Receipt PDF'**
  String get receiptPdf;

  /// No description provided for @receiptCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel receipt'**
  String get receiptCancel;

  /// No description provided for @pmBudgetTitle.
  ///
  /// In en, this message translates to:
  /// **'Budget vs spent'**
  String get pmBudgetTitle;

  /// No description provided for @pmEditBudgets.
  ///
  /// In en, this message translates to:
  /// **'Edit budgets'**
  String get pmEditBudgets;

  /// No description provided for @pmSpentOf.
  ///
  /// In en, this message translates to:
  /// **'{spent} of {budget}'**
  String pmSpentOf(String spent, String budget);

  /// No description provided for @pmSpentNoBudget.
  ///
  /// In en, this message translates to:
  /// **'{spent} spent · no budget'**
  String pmSpentNoBudget(String spent);

  /// No description provided for @pmCommitted.
  ///
  /// In en, this message translates to:
  /// **'{amount} ordered, not billed'**
  String pmCommitted(String amount);

  /// No description provided for @pmClient.
  ///
  /// In en, this message translates to:
  /// **'Client'**
  String get pmClient;

  /// No description provided for @pmContract.
  ///
  /// In en, this message translates to:
  /// **'Contract'**
  String get pmContract;

  /// No description provided for @pmInvoiced.
  ///
  /// In en, this message translates to:
  /// **'Invoiced'**
  String get pmInvoiced;

  /// No description provided for @pmReceived.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get pmReceived;

  /// No description provided for @pmBalanceDue.
  ///
  /// In en, this message translates to:
  /// **'Balance due {amount}'**
  String pmBalanceDue(String amount);

  /// No description provided for @pmMilestones.
  ///
  /// In en, this message translates to:
  /// **'Billing milestones'**
  String get pmMilestones;

  /// No description provided for @pmEditMilestones.
  ///
  /// In en, this message translates to:
  /// **'Edit milestones'**
  String get pmEditMilestones;

  /// No description provided for @pmMilestoneName.
  ///
  /// In en, this message translates to:
  /// **'Milestone'**
  String get pmMilestoneName;

  /// No description provided for @pmMilestoneAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount (₹)'**
  String get pmMilestoneAmount;

  /// No description provided for @pmAddMilestone.
  ///
  /// In en, this message translates to:
  /// **'Add milestone'**
  String get pmAddMilestone;

  /// No description provided for @pmPaid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get pmPaid;

  /// No description provided for @pmInvoicedAs.
  ///
  /// In en, this message translates to:
  /// **'Invoiced · {number}'**
  String pmInvoicedAs(String number);

  /// No description provided for @pmInvoices.
  ///
  /// In en, this message translates to:
  /// **'Invoices'**
  String get pmInvoices;

  /// No description provided for @pmReceipts.
  ///
  /// In en, this message translates to:
  /// **'Receipts'**
  String get pmReceipts;

  /// No description provided for @pmClientLedger.
  ///
  /// In en, this message translates to:
  /// **'Client ledger'**
  String get pmClientLedger;

  /// No description provided for @pmProjectLedger.
  ///
  /// In en, this message translates to:
  /// **'Project ledger'**
  String get pmProjectLedger;

  /// No description provided for @firmSettings.
  ///
  /// In en, this message translates to:
  /// **'Firm settings'**
  String get firmSettings;

  /// No description provided for @firmLegalName.
  ///
  /// In en, this message translates to:
  /// **'Legal name (on invoices)'**
  String get firmLegalName;

  /// No description provided for @firmAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get firmAddress;

  /// No description provided for @firmPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get firmPhone;

  /// No description provided for @firmEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get firmEmail;

  /// No description provided for @firmGstin.
  ///
  /// In en, this message translates to:
  /// **'GSTIN'**
  String get firmGstin;

  /// No description provided for @firmState.
  ///
  /// In en, this message translates to:
  /// **'State'**
  String get firmState;

  /// No description provided for @firmBankName.
  ///
  /// In en, this message translates to:
  /// **'Bank'**
  String get firmBankName;

  /// No description provided for @firmBankAccount.
  ///
  /// In en, this message translates to:
  /// **'Account number'**
  String get firmBankAccount;

  /// No description provided for @firmBankIfsc.
  ///
  /// In en, this message translates to:
  /// **'IFSC'**
  String get firmBankIfsc;

  /// No description provided for @firmUpi.
  ///
  /// In en, this message translates to:
  /// **'UPI ID'**
  String get firmUpi;

  /// No description provided for @firmTerms.
  ///
  /// In en, this message translates to:
  /// **'Invoice terms'**
  String get firmTerms;

  /// No description provided for @firmExpenseCap.
  ///
  /// In en, this message translates to:
  /// **'Flag single expenses above (₹)'**
  String get firmExpenseCap;

  /// No description provided for @firmLogo.
  ///
  /// In en, this message translates to:
  /// **'Upload logo'**
  String get firmLogo;

  /// No description provided for @firmSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved.'**
  String get firmSaved;

  /// No description provided for @homeMoneyExpenses.
  ///
  /// In en, this message translates to:
  /// **'{count} expenses to approve'**
  String homeMoneyExpenses(int count);

  /// No description provided for @homeMoneyOverBudget.
  ///
  /// In en, this message translates to:
  /// **'{count} heads over budget'**
  String homeMoneyOverBudget(int count);

  /// No description provided for @homeMoneyBillsDue.
  ///
  /// In en, this message translates to:
  /// **'{count} bills due this week'**
  String homeMoneyBillsDue(int count);

  /// No description provided for @homeMoneyBillsOverdue.
  ///
  /// In en, this message translates to:
  /// **'{count} bills overdue'**
  String homeMoneyBillsOverdue(int count);

  /// No description provided for @homeMoneyMissingGst.
  ///
  /// In en, this message translates to:
  /// **'{count} GST bills missing'**
  String homeMoneyMissingGst(int count);

  /// No description provided for @homeMoneyToConfirm.
  ///
  /// In en, this message translates to:
  /// **'{count} payments to confirm'**
  String homeMoneyToConfirm(int count);

  /// No description provided for @homeMoneyInvoicesOverdue.
  ///
  /// In en, this message translates to:
  /// **'{count} invoices overdue'**
  String homeMoneyInvoicesOverdue(int count);

  /// No description provided for @invOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get invOverdue;

  /// No description provided for @applyAdvance.
  ///
  /// In en, this message translates to:
  /// **'Apply to bills'**
  String get applyAdvance;

  /// No description provided for @applyReceipt.
  ///
  /// In en, this message translates to:
  /// **'Apply to invoices'**
  String get applyReceipt;

  /// No description provided for @applyLeft.
  ///
  /// In en, this message translates to:
  /// **'{amount} available'**
  String applyLeft(String amount);

  /// No description provided for @settleTitle.
  ///
  /// In en, this message translates to:
  /// **'Settle vendor'**
  String get settleTitle;

  /// No description provided for @settleBody.
  ///
  /// In en, this message translates to:
  /// **'Records the balance up to this date and locks this vendor\'s bills and payments on or before it. It can\'t be undone.'**
  String get settleBody;

  /// No description provided for @vendorSettleUpTo.
  ///
  /// In en, this message translates to:
  /// **'Up to {date}'**
  String vendorSettleUpTo(String date);

  /// No description provided for @errorAlreadySubmitted.
  ///
  /// In en, this message translates to:
  /// **'This report is already submitted. Reopen it first.'**
  String get errorAlreadySubmitted;

  /// No description provided for @dprTitle.
  ///
  /// In en, this message translates to:
  /// **'Daily progress report'**
  String get dprTitle;

  /// No description provided for @dprSectionManpower.
  ///
  /// In en, this message translates to:
  /// **'Manpower'**
  String get dprSectionManpower;

  /// No description provided for @dprSectionWork.
  ///
  /// In en, this message translates to:
  /// **'Work done'**
  String get dprSectionWork;

  /// No description provided for @dprSectionMaterial.
  ///
  /// In en, this message translates to:
  /// **'Material received and used'**
  String get dprSectionMaterial;

  /// No description provided for @dprSectionIssues.
  ///
  /// In en, this message translates to:
  /// **'Issues and hindrances'**
  String get dprSectionIssues;

  /// No description provided for @dprSectionSafety.
  ///
  /// In en, this message translates to:
  /// **'Safety'**
  String get dprSectionSafety;

  /// No description provided for @dprSectionTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow\'s plan'**
  String get dprSectionTomorrow;

  /// No description provided for @dprPlannedPresent.
  ///
  /// In en, this message translates to:
  /// **'Planned {planned} · Present {present}'**
  String dprPlannedPresent(int planned, int present);

  /// No description provided for @dprSubmittedBy.
  ///
  /// In en, this message translates to:
  /// **'Submitted by {name} on {when}'**
  String dprSubmittedBy(String name, String when);

  /// No description provided for @dprStatusDraft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get dprStatusDraft;

  /// No description provided for @dprStatusSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Submitted'**
  String get dprStatusSubmitted;

  /// No description provided for @dprWeather.
  ///
  /// In en, this message translates to:
  /// **'Weather'**
  String get dprWeather;

  /// No description provided for @dprManpowerNote.
  ///
  /// In en, this message translates to:
  /// **'Manpower note'**
  String get dprManpowerNote;

  /// No description provided for @dprHindrances.
  ///
  /// In en, this message translates to:
  /// **'Hindrances'**
  String get dprHindrances;

  /// No description provided for @dprSafetyNotes.
  ///
  /// In en, this message translates to:
  /// **'Safety notes'**
  String get dprSafetyNotes;

  /// No description provided for @dprTomorrowNote.
  ///
  /// In en, this message translates to:
  /// **'Notes for tomorrow'**
  String get dprTomorrowNote;

  /// No description provided for @dprNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing recorded'**
  String get dprNothing;

  /// No description provided for @dprNotMarked.
  ///
  /// In en, this message translates to:
  /// **'Not marked'**
  String get dprNotMarked;

  /// No description provided for @dprYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get dprYes;

  /// No description provided for @dprReceived.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get dprReceived;

  /// No description provided for @dprUsed.
  ///
  /// In en, this message translates to:
  /// **'Used'**
  String get dprUsed;

  /// No description provided for @dprNewToday.
  ///
  /// In en, this message translates to:
  /// **'new today'**
  String get dprNewToday;

  /// No description provided for @dprColName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get dprColName;

  /// No description provided for @dprColPlanned.
  ///
  /// In en, this message translates to:
  /// **'Planned'**
  String get dprColPlanned;

  /// No description provided for @dprColAttendance.
  ///
  /// In en, this message translates to:
  /// **'Attendance'**
  String get dprColAttendance;

  /// No description provided for @dprColActivity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get dprColActivity;

  /// No description provided for @dprColProgress.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get dprColProgress;

  /// No description provided for @dprColNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get dprColNote;

  /// No description provided for @dprColBy.
  ///
  /// In en, this message translates to:
  /// **'By'**
  String get dprColBy;

  /// No description provided for @dprColPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get dprColPhotos;

  /// No description provided for @dprColMovement.
  ///
  /// In en, this message translates to:
  /// **'Movement'**
  String get dprColMovement;

  /// No description provided for @dprColItem.
  ///
  /// In en, this message translates to:
  /// **'Item'**
  String get dprColItem;

  /// No description provided for @dprColQty.
  ///
  /// In en, this message translates to:
  /// **'Qty'**
  String get dprColQty;

  /// No description provided for @dprColTransport.
  ///
  /// In en, this message translates to:
  /// **'Transport and machines'**
  String get dprColTransport;

  /// No description provided for @dprColStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get dprColStatus;

  /// No description provided for @dprColIssue.
  ///
  /// In en, this message translates to:
  /// **'Issue'**
  String get dprColIssue;

  /// No description provided for @dprColOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get dprColOwner;

  /// No description provided for @dprColKind.
  ///
  /// In en, this message translates to:
  /// **'Kind'**
  String get dprColKind;

  /// No description provided for @dprKindWorker.
  ///
  /// In en, this message translates to:
  /// **'Worker'**
  String get dprKindWorker;

  /// No description provided for @dprKindContractor.
  ///
  /// In en, this message translates to:
  /// **'Contractor'**
  String get dprKindContractor;

  /// No description provided for @dprKindChowk.
  ///
  /// In en, this message translates to:
  /// **'Chowk'**
  String get dprKindChowk;

  /// No description provided for @alertBudgetCrossed.
  ///
  /// In en, this message translates to:
  /// **'Budget crossed'**
  String get alertBudgetCrossed;

  /// No description provided for @alertOffSitePunch.
  ///
  /// In en, this message translates to:
  /// **'Off-site punch'**
  String get alertOffSitePunch;

  /// No description provided for @alertMissedPunchOut.
  ///
  /// In en, this message translates to:
  /// **'Missed punch-out'**
  String get alertMissedPunchOut;

  /// No description provided for @alertLowStock.
  ///
  /// In en, this message translates to:
  /// **'Low stock'**
  String get alertLowStock;

  /// No description provided for @alertOverdueSnag.
  ///
  /// In en, this message translates to:
  /// **'Overdue snag'**
  String get alertOverdueSnag;

  /// No description provided for @planTodaysDpr.
  ///
  /// In en, this message translates to:
  /// **'Today\'s DPR'**
  String get planTodaysDpr;

  /// No description provided for @planRequestTransport.
  ///
  /// In en, this message translates to:
  /// **'Request transport / machine'**
  String get planRequestTransport;

  /// No description provided for @transportTitle.
  ///
  /// In en, this message translates to:
  /// **'Transport and machines'**
  String get transportTitle;

  /// No description provided for @transportNew.
  ///
  /// In en, this message translates to:
  /// **'New transport request'**
  String get transportNew;

  /// No description provided for @transportEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit transport request'**
  String get transportEditTitle;

  /// No description provided for @transportFilterMine.
  ///
  /// In en, this message translates to:
  /// **'Mine'**
  String get transportFilterMine;

  /// No description provided for @transportFilterToApprove.
  ///
  /// In en, this message translates to:
  /// **'To approve'**
  String get transportFilterToApprove;

  /// No description provided for @transportFilterOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get transportFilterOpen;

  /// No description provided for @transportFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get transportFilterAll;

  /// No description provided for @transportNone.
  ///
  /// In en, this message translates to:
  /// **'No transport requests here.'**
  String get transportNone;

  /// No description provided for @transportNeededOn.
  ///
  /// In en, this message translates to:
  /// **'Needed {date}'**
  String transportNeededOn(String date);

  /// No description provided for @transportNeededOnLabel.
  ///
  /// In en, this message translates to:
  /// **'Needed on'**
  String get transportNeededOnLabel;

  /// No description provided for @transportKindTransport.
  ///
  /// In en, this message translates to:
  /// **'Transport'**
  String get transportKindTransport;

  /// No description provided for @transportKindMachine.
  ///
  /// In en, this message translates to:
  /// **'Machine'**
  String get transportKindMachine;

  /// No description provided for @transportKindTool.
  ///
  /// In en, this message translates to:
  /// **'Tool'**
  String get transportKindTool;

  /// No description provided for @transportStatusDraft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get transportStatusDraft;

  /// No description provided for @transportStatusPendingApproval.
  ///
  /// In en, this message translates to:
  /// **'Pending approval'**
  String get transportStatusPendingApproval;

  /// No description provided for @transportStatusApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get transportStatusApproved;

  /// No description provided for @transportStatusAssigned.
  ///
  /// In en, this message translates to:
  /// **'Assigned'**
  String get transportStatusAssigned;

  /// No description provided for @transportStatusInProgress.
  ///
  /// In en, this message translates to:
  /// **'Picked up'**
  String get transportStatusInProgress;

  /// No description provided for @transportStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get transportStatusCompleted;

  /// No description provided for @transportStatusRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get transportStatusRejected;

  /// No description provided for @transportStatusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get transportStatusCancelled;

  /// No description provided for @transportProject.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get transportProject;

  /// No description provided for @transportWhat.
  ///
  /// In en, this message translates to:
  /// **'What is needed'**
  String get transportWhat;

  /// No description provided for @transportDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get transportDetails;

  /// No description provided for @transportFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get transportFrom;

  /// No description provided for @transportTo.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get transportTo;

  /// No description provided for @transportQty.
  ///
  /// In en, this message translates to:
  /// **'Quantity (optional)'**
  String get transportQty;

  /// No description provided for @transportDays.
  ///
  /// In en, this message translates to:
  /// **'Days needed'**
  String get transportDays;

  /// No description provided for @transportActivity.
  ///
  /// In en, this message translates to:
  /// **'For activity'**
  String get transportActivity;

  /// No description provided for @transportNoActivity.
  ///
  /// In en, this message translates to:
  /// **'No activity'**
  String get transportNoActivity;

  /// No description provided for @transportSaveDraft.
  ///
  /// In en, this message translates to:
  /// **'Save draft'**
  String get transportSaveDraft;

  /// No description provided for @transportSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit for approval'**
  String get transportSubmit;

  /// No description provided for @transportEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get transportEdit;

  /// No description provided for @transportApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get transportApprove;

  /// No description provided for @transportReject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get transportReject;

  /// No description provided for @transportRejectTitle.
  ///
  /// In en, this message translates to:
  /// **'Reject this request?'**
  String get transportRejectTitle;

  /// No description provided for @transportRejectReason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get transportRejectReason;

  /// No description provided for @transportAssign.
  ///
  /// In en, this message translates to:
  /// **'Assign'**
  String get transportAssign;

  /// No description provided for @transportReassign.
  ///
  /// In en, this message translates to:
  /// **'Change vendor'**
  String get transportReassign;

  /// No description provided for @transportAssignTitle.
  ///
  /// In en, this message translates to:
  /// **'Assign {number}'**
  String transportAssignTitle(String number);

  /// No description provided for @transportVendorLabel.
  ///
  /// In en, this message translates to:
  /// **'Vendor'**
  String get transportVendorLabel;

  /// No description provided for @transportRiderLabel.
  ///
  /// In en, this message translates to:
  /// **'Rider (optional)'**
  String get transportRiderLabel;

  /// No description provided for @transportNoRider.
  ///
  /// In en, this message translates to:
  /// **'No rider'**
  String get transportNoRider;

  /// No description provided for @transportAmountLabel.
  ///
  /// In en, this message translates to:
  /// **'Agreed amount (optional)'**
  String get transportAmountLabel;

  /// No description provided for @transportPickedUp.
  ///
  /// In en, this message translates to:
  /// **'Picked up'**
  String get transportPickedUp;

  /// No description provided for @transportCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get transportCompleted;

  /// No description provided for @transportPhotoHelp.
  ///
  /// In en, this message translates to:
  /// **'Take at least one photo as proof.'**
  String get transportPhotoHelp;

  /// No description provided for @transportAddPhoto.
  ///
  /// In en, this message translates to:
  /// **'Add photo'**
  String get transportAddPhoto;

  /// No description provided for @transportCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get transportCancel;

  /// No description provided for @transportCancelTitle.
  ///
  /// In en, this message translates to:
  /// **'Cancel {number}?'**
  String transportCancelTitle(String number);

  /// No description provided for @transportQtyValue.
  ///
  /// In en, this message translates to:
  /// **'Quantity {qty}'**
  String transportQtyValue(String qty);

  /// No description provided for @transportDaysValue.
  ///
  /// In en, this message translates to:
  /// **'{days} days'**
  String transportDaysValue(String days);

  /// No description provided for @transportForActivity.
  ///
  /// In en, this message translates to:
  /// **'For {activity}'**
  String transportForActivity(String activity);

  /// No description provided for @transportRaisedBy.
  ///
  /// In en, this message translates to:
  /// **'Raised by {name}'**
  String transportRaisedBy(String name);

  /// No description provided for @transportVendor.
  ///
  /// In en, this message translates to:
  /// **'Vendor: {name}'**
  String transportVendor(String name);

  /// No description provided for @transportRider.
  ///
  /// In en, this message translates to:
  /// **'Rider: {name}'**
  String transportRider(String name);

  /// No description provided for @transportAmount.
  ///
  /// In en, this message translates to:
  /// **'Agreed {amount}'**
  String transportAmount(String amount);

  /// No description provided for @transportPickedUpAt.
  ///
  /// In en, this message translates to:
  /// **'Picked up {when}'**
  String transportPickedUpAt(String when);

  /// No description provided for @transportCompletedAt.
  ///
  /// In en, this message translates to:
  /// **'Completed {when}'**
  String transportCompletedAt(String when);

  /// No description provided for @transportRejectedBecause.
  ///
  /// In en, this message translates to:
  /// **'Rejected: {reason}'**
  String transportRejectedBecause(String reason);

  /// No description provided for @transportPickupPhotos.
  ///
  /// In en, this message translates to:
  /// **'Pickup photos'**
  String get transportPickupPhotos;

  /// No description provided for @transportDropPhotos.
  ///
  /// In en, this message translates to:
  /// **'Drop photos'**
  String get transportDropPhotos;

  /// No description provided for @dprPrevDay.
  ///
  /// In en, this message translates to:
  /// **'Previous day'**
  String get dprPrevDay;

  /// No description provided for @dprNextDay.
  ///
  /// In en, this message translates to:
  /// **'Next day'**
  String get dprNextDay;

  /// No description provided for @dprShared.
  ///
  /// In en, this message translates to:
  /// **'Shared with client'**
  String get dprShared;

  /// No description provided for @dprSavedOnPhone.
  ///
  /// In en, this message translates to:
  /// **'Saved on this phone'**
  String get dprSavedOnPhone;

  /// No description provided for @dprSaved.
  ///
  /// In en, this message translates to:
  /// **'Report saved'**
  String get dprSaved;

  /// No description provided for @dprSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get dprSubmit;

  /// No description provided for @dprSubmitTitle.
  ///
  /// In en, this message translates to:
  /// **'Submit this report?'**
  String get dprSubmitTitle;

  /// No description provided for @dprSubmitHelp.
  ///
  /// In en, this message translates to:
  /// **'The report is frozen as it is now. An approver can reopen it.'**
  String get dprSubmitHelp;

  /// No description provided for @dprReopen.
  ///
  /// In en, this message translates to:
  /// **'Reopen'**
  String get dprReopen;

  /// No description provided for @dprShareWithClient.
  ///
  /// In en, this message translates to:
  /// **'Share with client'**
  String get dprShareWithClient;

  /// No description provided for @dprPdf.
  ///
  /// In en, this message translates to:
  /// **'PDF'**
  String get dprPdf;

  /// No description provided for @dprOpenProject.
  ///
  /// In en, this message translates to:
  /// **'Open project'**
  String get dprOpenProject;

  /// No description provided for @dprLogProgress.
  ///
  /// In en, this message translates to:
  /// **'Log progress'**
  String get dprLogProgress;

  /// No description provided for @dprRecordUse.
  ///
  /// In en, this message translates to:
  /// **'Record material used'**
  String get dprRecordUse;

  /// No description provided for @navReports.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get navReports;

  /// No description provided for @inboxTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get inboxTitle;

  /// No description provided for @inboxMarkAllRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all read'**
  String get inboxMarkAllRead;

  /// No description provided for @inboxEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet. Alerts about your projects will appear here.'**
  String get inboxEmpty;

  /// No description provided for @notificationSettings.
  ///
  /// In en, this message translates to:
  /// **'Notification settings'**
  String get notificationSettings;

  /// No description provided for @notificationSettingsHelp.
  ///
  /// In en, this message translates to:
  /// **'Choose how you hear about each kind of alert. Email goes to the address on your account.'**
  String get notificationSettingsHelp;

  /// No description provided for @notificationInApp.
  ///
  /// In en, this message translates to:
  /// **'In the app'**
  String get notificationInApp;

  /// No description provided for @notificationEmail.
  ///
  /// In en, this message translates to:
  /// **'By email'**
  String get notificationEmail;

  /// No description provided for @notificationEmailNeedsInApp.
  ///
  /// In en, this message translates to:
  /// **'Turn on in-app alerts to get emails too.'**
  String get notificationEmailNeedsInApp;

  /// No description provided for @dashOwnerTitle.
  ///
  /// In en, this message translates to:
  /// **'Firm overview'**
  String get dashOwnerTitle;

  /// No description provided for @dashPmTitle.
  ///
  /// In en, this message translates to:
  /// **'Your projects'**
  String get dashPmTitle;

  /// No description provided for @dashSiteTitle.
  ///
  /// In en, this message translates to:
  /// **'Site today'**
  String get dashSiteTitle;

  /// No description provided for @dashAccountsTitle.
  ///
  /// In en, this message translates to:
  /// **'Accounts'**
  String get dashAccountsTitle;

  /// No description provided for @dashSpent.
  ///
  /// In en, this message translates to:
  /// **'{spent} spent'**
  String dashSpent(String spent);

  /// No description provided for @dashSpentOf.
  ///
  /// In en, this message translates to:
  /// **'{spent} spent of {budget}'**
  String dashSpentOf(String spent, String budget);

  /// No description provided for @dashApprovals.
  ///
  /// In en, this message translates to:
  /// **'Waiting for approval'**
  String get dashApprovals;

  /// No description provided for @dashApproveMaterials.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 material request} other{{count} material requests}}'**
  String dashApproveMaterials(int count);

  /// No description provided for @dashApproveTransport.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 transport request} other{{count} transport requests}}'**
  String dashApproveTransport(int count);

  /// No description provided for @dashApproveExpenses.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 expense} other{{count} expenses}}'**
  String dashApproveExpenses(int count);

  /// No description provided for @dashApproveContractors.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 contractor payment request} other{{count} contractor payment requests}}'**
  String dashApproveContractors(int count);

  /// No description provided for @dashVendorDue7d.
  ///
  /// In en, this message translates to:
  /// **'Vendor bills due in 7 days: {amount}'**
  String dashVendorDue7d(String amount);

  /// No description provided for @dashClientDue.
  ///
  /// In en, this message translates to:
  /// **'Client balance due: {amount}'**
  String dashClientDue(String amount);

  /// No description provided for @dashToConfirm.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 payment to confirm} other{{count} payments to confirm}}'**
  String dashToConfirm(int count);

  /// No description provided for @dashExpensesMonth.
  ///
  /// In en, this message translates to:
  /// **'Expenses this month: {amount}'**
  String dashExpensesMonth(String amount);

  /// No description provided for @dashStockLow.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item low on stock} other{{count} items low on stock}}'**
  String dashStockLow(int count);

  /// No description provided for @dashWaiting2d.
  ///
  /// In en, this message translates to:
  /// **'Waiting more than 2 days'**
  String get dashWaiting2d;

  /// No description provided for @dashDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String dashDays(int count);

  /// No description provided for @dashNoProjects.
  ///
  /// In en, this message translates to:
  /// **'You are not on any live project.'**
  String get dashNoProjects;

  /// No description provided for @dashSlipping.
  ///
  /// In en, this message translates to:
  /// **'Slipping activities'**
  String get dashSlipping;

  /// No description provided for @dashDaysLate.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day late} other{{count} days late}}'**
  String dashDaysLate(int count);

  /// No description provided for @dashTodaysPlan.
  ///
  /// In en, this message translates to:
  /// **'Today\'s plan'**
  String get dashTodaysPlan;

  /// No description provided for @dashNothingPlanned.
  ///
  /// In en, this message translates to:
  /// **'Nobody planned for today.'**
  String get dashNothingPlanned;

  /// No description provided for @dashOpenIssues.
  ///
  /// In en, this message translates to:
  /// **'Open issues'**
  String get dashOpenIssues;

  /// No description provided for @dashOpenDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{opened today} =1{open 1 day} other{open {count} days}}'**
  String dashOpenDays(int count);

  /// No description provided for @dashVendorOutstanding.
  ///
  /// In en, this message translates to:
  /// **'Owed to vendors: {amount}'**
  String dashVendorOutstanding(String amount);

  /// No description provided for @dashVendorOverdue.
  ///
  /// In en, this message translates to:
  /// **'{amount} overdue'**
  String dashVendorOverdue(String amount);

  /// No description provided for @dashUnverifiedVendor.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 vendor payment to verify} other{{count} vendor payments to verify}}'**
  String dashUnverifiedVendor(int count);

  /// No description provided for @dashUnverifiedLabour.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 labour payment to verify} other{{count} labour payments to verify}}'**
  String dashUnverifiedLabour(int count);

  /// No description provided for @dashGstMissing.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 GST bill missing} other{{count} GST bills missing}}'**
  String dashGstMissing(int count);

  /// No description provided for @dashBillPending.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 delivery waiting for its bill} other{{count} deliveries waiting for their bills}}'**
  String dashBillPending(int count);

  /// No description provided for @dashAllClear.
  ///
  /// In en, this message translates to:
  /// **'Nothing waiting.'**
  String get dashAllClear;

  /// No description provided for @reportsTitle.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get reportsTitle;

  /// No description provided for @reportKindProjectSummary.
  ///
  /// In en, this message translates to:
  /// **'Project summary'**
  String get reportKindProjectSummary;

  /// No description provided for @reportKindSpend.
  ///
  /// In en, this message translates to:
  /// **'Spend by head'**
  String get reportKindSpend;

  /// No description provided for @reportKindPayments.
  ///
  /// In en, this message translates to:
  /// **'Payments register'**
  String get reportKindPayments;

  /// No description provided for @reportKindAttendance.
  ///
  /// In en, this message translates to:
  /// **'Attendance'**
  String get reportKindAttendance;

  /// No description provided for @reportKindDpr.
  ///
  /// In en, this message translates to:
  /// **'Daily progress report'**
  String get reportKindDpr;

  /// No description provided for @reportFreqDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily'**
  String get reportFreqDaily;

  /// No description provided for @reportFreqWeekly.
  ///
  /// In en, this message translates to:
  /// **'Weekly'**
  String get reportFreqWeekly;

  /// No description provided for @reportFreqMonthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get reportFreqMonthly;

  /// No description provided for @reportPickProject.
  ///
  /// In en, this message translates to:
  /// **'Pick a project to see its report.'**
  String get reportPickProject;

  /// No description provided for @reportExcel.
  ///
  /// In en, this message translates to:
  /// **'Excel'**
  String get reportExcel;

  /// No description provided for @reportEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing in this period.'**
  String get reportEmpty;

  /// No description provided for @schedulesTitle.
  ///
  /// In en, this message translates to:
  /// **'Emailed reports'**
  String get schedulesTitle;

  /// No description provided for @schedulesHelp.
  ///
  /// In en, this message translates to:
  /// **'Reports are sent as a PDF for the period just ended: yesterday, last week (Monday to Sunday) or last month.'**
  String get schedulesHelp;

  /// No description provided for @schedulesNone.
  ///
  /// In en, this message translates to:
  /// **'No reports are scheduled.'**
  String get schedulesNone;

  /// No description provided for @scheduleNew.
  ///
  /// In en, this message translates to:
  /// **'New schedule'**
  String get scheduleNew;

  /// No description provided for @scheduleEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit schedule'**
  String get scheduleEdit;

  /// No description provided for @scheduleReport.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get scheduleReport;

  /// No description provided for @scheduleFrequency.
  ///
  /// In en, this message translates to:
  /// **'How often'**
  String get scheduleFrequency;

  /// No description provided for @scheduleProject.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get scheduleProject;

  /// No description provided for @scheduleRecipients.
  ///
  /// In en, this message translates to:
  /// **'Send to'**
  String get scheduleRecipients;

  /// No description provided for @scheduleRecipientsHelp.
  ///
  /// In en, this message translates to:
  /// **'Type an email address and press Enter. Up to 20.'**
  String get scheduleRecipientsHelp;

  /// No description provided for @scheduleBadEmail.
  ///
  /// In en, this message translates to:
  /// **'Fix or remove the addresses marked in red.'**
  String get scheduleBadEmail;

  /// No description provided for @scheduleSendHour.
  ///
  /// In en, this message translates to:
  /// **'Send at'**
  String get scheduleSendHour;

  /// No description provided for @scheduleActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get scheduleActive;

  /// No description provided for @moveConsumption.
  ///
  /// In en, this message translates to:
  /// **'Used on site'**
  String get moveConsumption;

  /// No description provided for @errorDuplicateLead.
  ///
  /// In en, this message translates to:
  /// **'A lead with this phone number already exists.'**
  String get errorDuplicateLead;

  /// No description provided for @errorApprovalsPending.
  ///
  /// In en, this message translates to:
  /// **'This activity waits for client approvals.'**
  String get errorApprovalsPending;

  /// No description provided for @errorSignoffPending.
  ///
  /// In en, this message translates to:
  /// **'The client hasn\'t signed off the handover yet.'**
  String get errorSignoffPending;

  /// No description provided for @errorApprovalLocked.
  ///
  /// In en, this message translates to:
  /// **'This item is approved and locked. Raise a change instead.'**
  String get errorApprovalLocked;

  /// No description provided for @alertLeadFollowUp.
  ///
  /// In en, this message translates to:
  /// **'Lead follow-ups'**
  String get alertLeadFollowUp;

  /// No description provided for @alertApprovalPending.
  ///
  /// In en, this message translates to:
  /// **'Design approvals waiting'**
  String get alertApprovalPending;

  /// No description provided for @alertApprovalOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue design approvals'**
  String get alertApprovalOverdue;

  /// No description provided for @navLeads.
  ///
  /// In en, this message translates to:
  /// **'Leads'**
  String get navLeads;

  /// No description provided for @leadsTitle.
  ///
  /// In en, this message translates to:
  /// **'Leads'**
  String get leadsTitle;

  /// No description provided for @leadsToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get leadsToday;

  /// No description provided for @leadsTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get leadsTomorrow;

  /// No description provided for @leadsOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get leadsOverdue;

  /// No description provided for @leadsOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get leadsOpen;

  /// No description provided for @leadsAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get leadsAll;

  /// No description provided for @leadsSearch.
  ///
  /// In en, this message translates to:
  /// **'Search name, phone or tag'**
  String get leadsSearch;

  /// No description provided for @leadsNone.
  ///
  /// In en, this message translates to:
  /// **'No leads here.'**
  String get leadsNone;

  /// No description provided for @leadsImport.
  ///
  /// In en, this message translates to:
  /// **'Import leads'**
  String get leadsImport;

  /// No description provided for @leadsExport.
  ///
  /// In en, this message translates to:
  /// **'Export CSV'**
  String get leadsExport;

  /// No description provided for @leadNew.
  ///
  /// In en, this message translates to:
  /// **'New lead'**
  String get leadNew;

  /// No description provided for @leadEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit lead'**
  String get leadEdit;

  /// No description provided for @leadName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get leadName;

  /// No description provided for @leadPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get leadPhone;

  /// No description provided for @leadEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get leadEmail;

  /// No description provided for @leadSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get leadSource;

  /// No description provided for @leadStage.
  ///
  /// In en, this message translates to:
  /// **'Stage'**
  String get leadStage;

  /// No description provided for @leadFollowUp.
  ///
  /// In en, this message translates to:
  /// **'Follow-up date'**
  String get leadFollowUp;

  /// No description provided for @leadFollowUpNote.
  ///
  /// In en, this message translates to:
  /// **'Follow-up note'**
  String get leadFollowUpNote;

  /// No description provided for @leadLocation.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get leadLocation;

  /// No description provided for @leadTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get leadTags;

  /// No description provided for @leadTagsHelp.
  ///
  /// In en, this message translates to:
  /// **'Tags (comma-separated)'**
  String get leadTagsHelp;

  /// No description provided for @leadProjectType.
  ///
  /// In en, this message translates to:
  /// **'Project type'**
  String get leadProjectType;

  /// No description provided for @leadAreaLabel.
  ///
  /// In en, this message translates to:
  /// **'Area (sq ft)'**
  String get leadAreaLabel;

  /// No description provided for @leadBudgetLabel.
  ///
  /// In en, this message translates to:
  /// **'Budget'**
  String get leadBudgetLabel;

  /// No description provided for @leadOwnerLabel.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get leadOwnerLabel;

  /// No description provided for @leadNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get leadNotSet;

  /// No description provided for @leadLastCall.
  ///
  /// In en, this message translates to:
  /// **'Last call: {outcome}'**
  String leadLastCall(String outcome);

  /// No description provided for @leadFrom.
  ///
  /// In en, this message translates to:
  /// **'From {source}'**
  String leadFrom(String source);

  /// No description provided for @leadArea.
  ///
  /// In en, this message translates to:
  /// **'{area} sq ft'**
  String leadArea(String area);

  /// No description provided for @leadBudget.
  ///
  /// In en, this message translates to:
  /// **'Budget {amount}'**
  String leadBudget(String amount);

  /// No description provided for @leadOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner: {name}'**
  String leadOwner(String name);

  /// No description provided for @leadLostTitle.
  ///
  /// In en, this message translates to:
  /// **'Mark as lost'**
  String get leadLostTitle;

  /// No description provided for @leadLostReason.
  ///
  /// In en, this message translates to:
  /// **'Why was it lost?'**
  String get leadLostReason;

  /// No description provided for @leadLostBecause.
  ///
  /// In en, this message translates to:
  /// **'Lost: {reason}'**
  String leadLostBecause(String reason);

  /// No description provided for @leadNoFollowUp.
  ///
  /// In en, this message translates to:
  /// **'No follow-up set'**
  String get leadNoFollowUp;

  /// No description provided for @leadFollowUpOn.
  ///
  /// In en, this message translates to:
  /// **'Follow up on {date}'**
  String leadFollowUpOn(String date);

  /// No description provided for @leadCall.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get leadCall;

  /// No description provided for @leadWhatsapp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp'**
  String get leadWhatsapp;

  /// No description provided for @leadWhatsappPick.
  ///
  /// In en, this message translates to:
  /// **'Pick a message'**
  String get leadWhatsappPick;

  /// No description provided for @leadWhatsappBlank.
  ///
  /// In en, this message translates to:
  /// **'Blank message'**
  String get leadWhatsappBlank;

  /// No description provided for @leadLogCall.
  ///
  /// In en, this message translates to:
  /// **'Log call'**
  String get leadLogCall;

  /// No description provided for @leadCallNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get leadCallNote;

  /// No description provided for @leadNextFollowUp.
  ///
  /// In en, this message translates to:
  /// **'Next follow-up'**
  String get leadNextFollowUp;

  /// No description provided for @leadConvert.
  ///
  /// In en, this message translates to:
  /// **'Convert to project'**
  String get leadConvert;

  /// No description provided for @leadConvertTitle.
  ///
  /// In en, this message translates to:
  /// **'Convert to a project'**
  String get leadConvertTitle;

  /// No description provided for @leadConvertHelp.
  ///
  /// In en, this message translates to:
  /// **'Creates the project with this client\'s details and invites the client to the portal.'**
  String get leadConvertHelp;

  /// No description provided for @leadProjectName.
  ///
  /// In en, this message translates to:
  /// **'Project name'**
  String get leadProjectName;

  /// No description provided for @leadProjectStart.
  ///
  /// In en, this message translates to:
  /// **'Start date'**
  String get leadProjectStart;

  /// No description provided for @leadSiteAddress.
  ///
  /// In en, this message translates to:
  /// **'Site address'**
  String get leadSiteAddress;

  /// No description provided for @leadOpenProject.
  ///
  /// In en, this message translates to:
  /// **'Open project'**
  String get leadOpenProject;

  /// No description provided for @leadCalls.
  ///
  /// In en, this message translates to:
  /// **'Calls'**
  String get leadCalls;

  /// No description provided for @leadNoCalls.
  ///
  /// In en, this message translates to:
  /// **'No calls yet.'**
  String get leadNoCalls;

  /// No description provided for @leadStageNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get leadStageNew;

  /// No description provided for @leadStageContacted.
  ///
  /// In en, this message translates to:
  /// **'Contacted'**
  String get leadStageContacted;

  /// No description provided for @leadStageSiteVisit.
  ///
  /// In en, this message translates to:
  /// **'Site visit'**
  String get leadStageSiteVisit;

  /// No description provided for @leadStageDesignPresented.
  ///
  /// In en, this message translates to:
  /// **'Design presented'**
  String get leadStageDesignPresented;

  /// No description provided for @leadStageQuotationSent.
  ///
  /// In en, this message translates to:
  /// **'Quotation sent'**
  String get leadStageQuotationSent;

  /// No description provided for @leadStageNegotiation.
  ///
  /// In en, this message translates to:
  /// **'Negotiation'**
  String get leadStageNegotiation;

  /// No description provided for @leadStageWon.
  ///
  /// In en, this message translates to:
  /// **'Won'**
  String get leadStageWon;

  /// No description provided for @leadStageLost.
  ///
  /// In en, this message translates to:
  /// **'Lost'**
  String get leadStageLost;

  /// No description provided for @callConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get callConnected;

  /// No description provided for @callNoAnswer.
  ///
  /// In en, this message translates to:
  /// **'No answer'**
  String get callNoAnswer;

  /// No description provided for @callBusy.
  ///
  /// In en, this message translates to:
  /// **'Busy'**
  String get callBusy;

  /// No description provided for @callCallback.
  ///
  /// In en, this message translates to:
  /// **'Call back'**
  String get callCallback;

  /// No description provided for @callNotInterested.
  ///
  /// In en, this message translates to:
  /// **'Not interested'**
  String get callNotInterested;

  /// No description provided for @callWrongNumber.
  ///
  /// In en, this message translates to:
  /// **'Wrong number'**
  String get callWrongNumber;

  /// No description provided for @leadImportHelp.
  ///
  /// In en, this message translates to:
  /// **'Pick a CSV or Excel file with a name and a phone column. Numbers already in your leads are reported, not added.'**
  String get leadImportHelp;

  /// No description provided for @leadImportPick.
  ///
  /// In en, this message translates to:
  /// **'Pick a file'**
  String get leadImportPick;

  /// No description provided for @leadImportResult.
  ///
  /// In en, this message translates to:
  /// **'{added} added · {duplicates} duplicates · {skipped} skipped'**
  String leadImportResult(int added, int duplicates, int skipped);

  /// No description provided for @leadImportDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Already a lead: {phone}'**
  String leadImportDuplicate(String phone);

  /// No description provided for @leadImportInvalid.
  ///
  /// In en, this message translates to:
  /// **'Skipped: no name or a bad phone number'**
  String get leadImportInvalid;

  /// No description provided for @templatesNone.
  ///
  /// In en, this message translates to:
  /// **'No templates yet.'**
  String get templatesNone;

  /// No description provided for @templateNew.
  ///
  /// In en, this message translates to:
  /// **'New template'**
  String get templateNew;

  /// No description provided for @templateEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit template'**
  String get templateEdit;

  /// No description provided for @templateBody.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get templateBody;

  /// No description provided for @templateBodyHelp.
  ///
  /// In en, this message translates to:
  /// **'{a} and {b} are filled in when you send.'**
  String templateBodyHelp(String a, String b);

  /// No description provided for @msgTemplatesTitle.
  ///
  /// In en, this message translates to:
  /// **'Message templates'**
  String get msgTemplatesTitle;

  /// No description provided for @msgTemplateName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get msgTemplateName;

  /// No description provided for @tabApprovals.
  ///
  /// In en, this message translates to:
  /// **'Approvals'**
  String get tabApprovals;

  /// No description provided for @approvalsTitle.
  ///
  /// In en, this message translates to:
  /// **'Design approval'**
  String get approvalsTitle;

  /// No description provided for @approvalsNone.
  ///
  /// In en, this message translates to:
  /// **'No approval items yet.'**
  String get approvalsNone;

  /// No description provided for @approvalNew.
  ///
  /// In en, this message translates to:
  /// **'New approval item'**
  String get approvalNew;

  /// No description provided for @approvalTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get approvalTitle;

  /// No description provided for @approvalRoom.
  ///
  /// In en, this message translates to:
  /// **'Room'**
  String get approvalRoom;

  /// No description provided for @approvalDue.
  ///
  /// In en, this message translates to:
  /// **'Due date'**
  String get approvalDue;

  /// No description provided for @approvalDueOn.
  ///
  /// In en, this message translates to:
  /// **'Due {date}'**
  String approvalDueOn(String date);

  /// No description provided for @approvalBlocks.
  ///
  /// In en, this message translates to:
  /// **'Block linked activities'**
  String get approvalBlocks;

  /// No description provided for @approvalBlocksHelp.
  ///
  /// In en, this message translates to:
  /// **'Linked activities can\'t start until this is approved.'**
  String get approvalBlocksHelp;

  /// No description provided for @approvalSaveDetails.
  ///
  /// In en, this message translates to:
  /// **'Save details'**
  String get approvalSaveDetails;

  /// No description provided for @approvalRevision.
  ///
  /// In en, this message translates to:
  /// **'Revision R{n}'**
  String approvalRevision(int n);

  /// No description provided for @approvalNoOptions.
  ///
  /// In en, this message translates to:
  /// **'No options in this revision yet.'**
  String get approvalNoOptions;

  /// No description provided for @approvalAddOption.
  ///
  /// In en, this message translates to:
  /// **'Add option'**
  String get approvalAddOption;

  /// No description provided for @approvalSend.
  ///
  /// In en, this message translates to:
  /// **'Send to client'**
  String get approvalSend;

  /// No description provided for @approvalChange.
  ///
  /// In en, this message translates to:
  /// **'Change after approval'**
  String get approvalChange;

  /// No description provided for @approvalChangeHelp.
  ///
  /// In en, this message translates to:
  /// **'This raises a variation (it may carry a cost) and reopens the item for a new revision.'**
  String get approvalChangeHelp;

  /// No description provided for @approvalChangeReason.
  ///
  /// In en, this message translates to:
  /// **'What changes and why'**
  String get approvalChangeReason;

  /// No description provided for @approvalChangeAmount.
  ///
  /// In en, this message translates to:
  /// **'Extra cost'**
  String get approvalChangeAmount;

  /// No description provided for @approvalChangeConfirm.
  ///
  /// In en, this message translates to:
  /// **'Raise change'**
  String get approvalChangeConfirm;

  /// No description provided for @approvalChangeDone.
  ///
  /// In en, this message translates to:
  /// **'Variation created; the item is open for the next revision.'**
  String get approvalChangeDone;

  /// No description provided for @approvalOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get approvalOverdue;

  /// No description provided for @approvalApprovedOn.
  ///
  /// In en, this message translates to:
  /// **'Approved {when} · {option}'**
  String approvalApprovedOn(String when, String option);

  /// No description provided for @approvalPriceDiff.
  ///
  /// In en, this message translates to:
  /// **'Price difference {amount}'**
  String approvalPriceDiff(String amount);

  /// No description provided for @approvalOptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Option name'**
  String get approvalOptionLabel;

  /// No description provided for @approvalOptionCode.
  ///
  /// In en, this message translates to:
  /// **'Code or shade number'**
  String get approvalOptionCode;

  /// No description provided for @approvalOptionBrand.
  ///
  /// In en, this message translates to:
  /// **'Brand'**
  String get approvalOptionBrand;

  /// No description provided for @approvalOptionPrice.
  ///
  /// In en, this message translates to:
  /// **'Price difference (optional, − for less)'**
  String get approvalOptionPrice;

  /// No description provided for @approvalOptionNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get approvalOptionNotes;

  /// No description provided for @approvalAddPhoto.
  ///
  /// In en, this message translates to:
  /// **'Add photos'**
  String get approvalAddPhoto;

  /// No description provided for @approvalAddFile.
  ///
  /// In en, this message translates to:
  /// **'Add PDF'**
  String get approvalAddFile;

  /// No description provided for @approvalStatusDraft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get approvalStatusDraft;

  /// No description provided for @approvalStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for client'**
  String get approvalStatusPending;

  /// No description provided for @approvalStatusApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get approvalStatusApproved;

  /// No description provided for @approvalStatusChanges.
  ///
  /// In en, this message translates to:
  /// **'Changes asked'**
  String get approvalStatusChanges;

  /// No description provided for @approvalStatusRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get approvalStatusRejected;

  /// No description provided for @approvalCatLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get approvalCatLayout;

  /// No description provided for @approvalCatRender.
  ///
  /// In en, this message translates to:
  /// **'3D render'**
  String get approvalCatRender;

  /// No description provided for @approvalCatLaminate.
  ///
  /// In en, this message translates to:
  /// **'Laminate'**
  String get approvalCatLaminate;

  /// No description provided for @approvalCatVeneer.
  ///
  /// In en, this message translates to:
  /// **'Veneer'**
  String get approvalCatVeneer;

  /// No description provided for @approvalCatTile.
  ///
  /// In en, this message translates to:
  /// **'Tile'**
  String get approvalCatTile;

  /// No description provided for @approvalCatStone.
  ///
  /// In en, this message translates to:
  /// **'Stone'**
  String get approvalCatStone;

  /// No description provided for @approvalCatPaint.
  ///
  /// In en, this message translates to:
  /// **'Paint shade'**
  String get approvalCatPaint;

  /// No description provided for @approvalCatHardware.
  ///
  /// In en, this message translates to:
  /// **'Hardware'**
  String get approvalCatHardware;

  /// No description provided for @approvalCatFabric.
  ///
  /// In en, this message translates to:
  /// **'Fabric'**
  String get approvalCatFabric;

  /// No description provided for @approvalCatLight.
  ///
  /// In en, this message translates to:
  /// **'Light fixture'**
  String get approvalCatLight;

  /// No description provided for @approvalCatOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get approvalCatOther;

  /// No description provided for @approvalRespApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get approvalRespApproved;

  /// No description provided for @approvalRespRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get approvalRespRejected;

  /// No description provided for @approvalRespChanges.
  ///
  /// In en, this message translates to:
  /// **'Asked for changes'**
  String get approvalRespChanges;

  /// No description provided for @homeOverdueApprovals.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 approval overdue} other{{count} approvals overdue}}'**
  String homeOverdueApprovals(int count);

  /// No description provided for @approvalOverdueRow.
  ///
  /// In en, this message translates to:
  /// **'{title} · {days, plural, =1{1 day} other{{days} days}} overdue'**
  String approvalOverdueRow(String title, int days);

  /// No description provided for @portalTitle.
  ///
  /// In en, this message translates to:
  /// **'Your project'**
  String get portalTitle;

  /// No description provided for @portalWelcome.
  ///
  /// In en, this message translates to:
  /// **'Your projects'**
  String get portalWelcome;

  /// No description provided for @portalNoProjects.
  ///
  /// In en, this message translates to:
  /// **'No projects are shared with you yet.'**
  String get portalNoProjects;

  /// No description provided for @portalNext.
  ///
  /// In en, this message translates to:
  /// **'Next: {activity}'**
  String portalNext(String activity);

  /// No description provided for @portalNextOn.
  ///
  /// In en, this message translates to:
  /// **'Next: {activity} · {date}'**
  String portalNextOn(String activity, String date);

  /// No description provided for @portalPendingApprovals.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 approval waiting for you} other{{count} approvals waiting for you}}'**
  String portalPendingApprovals(int count);

  /// No description provided for @portalTabProgress.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get portalTabProgress;

  /// No description provided for @portalTabPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get portalTabPhotos;

  /// No description provided for @portalTabReports.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get portalTabReports;

  /// No description provided for @portalTabMoney.
  ///
  /// In en, this message translates to:
  /// **'Payments'**
  String get portalTabMoney;

  /// No description provided for @portalTabChanges.
  ///
  /// In en, this message translates to:
  /// **'Changes'**
  String get portalTabChanges;

  /// No description provided for @portalTabApprovals.
  ///
  /// In en, this message translates to:
  /// **'Approvals'**
  String get portalTabApprovals;

  /// No description provided for @portalTabHandover.
  ///
  /// In en, this message translates to:
  /// **'Handover'**
  String get portalTabHandover;

  /// No description provided for @portalTabComments.
  ///
  /// In en, this message translates to:
  /// **'Comments'**
  String get portalTabComments;

  /// No description provided for @portalComplete.
  ///
  /// In en, this message translates to:
  /// **'{pct} % complete'**
  String portalComplete(int pct);

  /// No description provided for @portalUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Coming up'**
  String get portalUpcoming;

  /// No description provided for @portalNoPhotos.
  ///
  /// In en, this message translates to:
  /// **'No photos yet.'**
  String get portalNoPhotos;

  /// No description provided for @portalNoReports.
  ///
  /// In en, this message translates to:
  /// **'No reports shared yet.'**
  String get portalNoReports;

  /// No description provided for @portalBalanceDue.
  ///
  /// In en, this message translates to:
  /// **'Balance due {amount}'**
  String portalBalanceDue(String amount);

  /// No description provided for @portalInvoices.
  ///
  /// In en, this message translates to:
  /// **'Invoices'**
  String get portalInvoices;

  /// No description provided for @portalNoInvoices.
  ///
  /// In en, this message translates to:
  /// **'No invoices yet.'**
  String get portalNoInvoices;

  /// No description provided for @portalInvoiceBalance.
  ///
  /// In en, this message translates to:
  /// **'{amount} due'**
  String portalInvoiceBalance(String amount);

  /// No description provided for @portalPayments.
  ///
  /// In en, this message translates to:
  /// **'Payments received'**
  String get portalPayments;

  /// No description provided for @portalNoPayments.
  ///
  /// In en, this message translates to:
  /// **'No payments recorded yet.'**
  String get portalNoPayments;

  /// No description provided for @portalNoChanges.
  ///
  /// In en, this message translates to:
  /// **'No changes so far.'**
  String get portalNoChanges;

  /// No description provided for @portalApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get portalApprove;

  /// No description provided for @portalReject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get portalReject;

  /// No description provided for @portalApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get portalApproved;

  /// No description provided for @portalRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get portalRejected;

  /// No description provided for @portalRejectChange.
  ///
  /// In en, this message translates to:
  /// **'Reject this change?'**
  String get portalRejectChange;

  /// No description provided for @portalReason.
  ///
  /// In en, this message translates to:
  /// **'Tell the team why'**
  String get portalReason;

  /// No description provided for @portalNoApprovals.
  ///
  /// In en, this message translates to:
  /// **'Nothing to approve.'**
  String get portalNoApprovals;

  /// No description provided for @portalSnagList.
  ///
  /// In en, this message translates to:
  /// **'Snag list'**
  String get portalSnagList;

  /// No description provided for @portalNoSnags.
  ///
  /// In en, this message translates to:
  /// **'No snags listed.'**
  String get portalNoSnags;

  /// No description provided for @portalSnagSignoff.
  ///
  /// In en, this message translates to:
  /// **'Snag list sign-off'**
  String get portalSnagSignoff;

  /// No description provided for @portalHandoverSignoff.
  ///
  /// In en, this message translates to:
  /// **'Final handover sign-off'**
  String get portalHandoverSignoff;

  /// No description provided for @portalSnagsOpen.
  ///
  /// In en, this message translates to:
  /// **'Snags still open'**
  String get portalSnagsOpen;

  /// No description provided for @portalSignedOff.
  ///
  /// In en, this message translates to:
  /// **'Signed off'**
  String get portalSignedOff;

  /// No description provided for @portalNotSignedOff.
  ///
  /// In en, this message translates to:
  /// **'Not signed off'**
  String get portalNotSignedOff;

  /// No description provided for @portalAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get portalAccept;

  /// No description provided for @portalNotYet.
  ///
  /// In en, this message translates to:
  /// **'Not yet'**
  String get portalNotYet;

  /// No description provided for @portalWhatsMissing.
  ///
  /// In en, this message translates to:
  /// **'What is missing?'**
  String get portalWhatsMissing;

  /// No description provided for @portalNoComments.
  ///
  /// In en, this message translates to:
  /// **'No comments yet.'**
  String get portalNoComments;

  /// No description provided for @portalCommentHint.
  ///
  /// In en, this message translates to:
  /// **'Write to the team'**
  String get portalCommentHint;

  /// No description provided for @portalSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get portalSend;

  /// No description provided for @portalApproveOption.
  ///
  /// In en, this message translates to:
  /// **'Approve this option'**
  String get portalApproveOption;

  /// No description provided for @portalAskChanges.
  ///
  /// In en, this message translates to:
  /// **'Ask for changes'**
  String get portalAskChanges;

  /// No description provided for @portalWaitingForDesigner.
  ///
  /// In en, this message translates to:
  /// **'Your answer is with the designer; a new revision will come here.'**
  String get portalWaitingForDesigner;

  /// No description provided for @commentsClientVisible.
  ///
  /// In en, this message translates to:
  /// **'Client can see this'**
  String get commentsClientVisible;

  /// No description provided for @commentsShareWithClient.
  ///
  /// In en, this message translates to:
  /// **'Visible to the client'**
  String get commentsShareWithClient;

  /// No description provided for @errorOverBilled.
  ///
  /// In en, this message translates to:
  /// **'More than the measured quantity would be billed.'**
  String get errorOverBilled;

  /// No description provided for @tabBoq.
  ///
  /// In en, this message translates to:
  /// **'BOQ'**
  String get tabBoq;

  /// No description provided for @boqImport.
  ///
  /// In en, this message translates to:
  /// **'Import BOQ'**
  String get boqImport;

  /// No description provided for @boqRunningBill.
  ///
  /// In en, this message translates to:
  /// **'Running bill'**
  String get boqRunningBill;

  /// No description provided for @boqNone.
  ///
  /// In en, this message translates to:
  /// **'No BOQ lines yet. Import the client\'s BOQ to start.'**
  String get boqNone;

  /// No description provided for @boqUncategorised.
  ///
  /// In en, this message translates to:
  /// **'Other items'**
  String get boqUncategorised;

  /// No description provided for @boqContractTotal.
  ///
  /// In en, this message translates to:
  /// **'Contract {amount}'**
  String boqContractTotal(String amount);

  /// No description provided for @boqDoneTotal.
  ///
  /// In en, this message translates to:
  /// **'Done {amount}'**
  String boqDoneTotal(String amount);

  /// No description provided for @boqBilledTotal.
  ///
  /// In en, this message translates to:
  /// **'Billed {amount}'**
  String boqBilledTotal(String amount);

  /// No description provided for @boqChanges.
  ///
  /// In en, this message translates to:
  /// **'changes {qty}'**
  String boqChanges(String qty);

  /// No description provided for @boqBilledQty.
  ///
  /// In en, this message translates to:
  /// **'billed {qty} {unit}'**
  String boqBilledQty(String qty, String unit);

  /// No description provided for @boqLineMoney.
  ///
  /// In en, this message translates to:
  /// **'{rate} each · contract {contract} · done {done}'**
  String boqLineMoney(String rate, String contract, String done);

  /// No description provided for @boqMeasure.
  ///
  /// In en, this message translates to:
  /// **'Measure'**
  String get boqMeasure;

  /// No description provided for @boqChangeOrder.
  ///
  /// In en, this message translates to:
  /// **'Change order'**
  String get boqChangeOrder;

  /// No description provided for @boqHistory.
  ///
  /// In en, this message translates to:
  /// **'MB history'**
  String get boqHistory;

  /// No description provided for @boqChangeDone.
  ///
  /// In en, this message translates to:
  /// **'Change order created as a draft variation.'**
  String get boqChangeDone;

  /// No description provided for @boqMeasureTitle.
  ///
  /// In en, this message translates to:
  /// **'Measure · {item}'**
  String boqMeasureTitle(String item);

  /// No description provided for @boqMeasured.
  ///
  /// In en, this message translates to:
  /// **'Measured {done} of {contract} {unit}'**
  String boqMeasured(String done, String contract, String unit);

  /// No description provided for @boqQty.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get boqQty;

  /// No description provided for @boqMeasuredOn.
  ///
  /// In en, this message translates to:
  /// **'Measured on'**
  String get boqMeasuredOn;

  /// No description provided for @boqNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get boqNote;

  /// No description provided for @boqChangeTitle.
  ///
  /// In en, this message translates to:
  /// **'Title (optional)'**
  String get boqChangeTitle;

  /// No description provided for @boqChangeQty.
  ///
  /// In en, this message translates to:
  /// **'Quantity change (− to reduce)'**
  String get boqChangeQty;

  /// No description provided for @boqChangeAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount (optional)'**
  String get boqChangeAmount;

  /// No description provided for @boqChangeDefault.
  ///
  /// In en, this message translates to:
  /// **'Default {amount}'**
  String boqChangeDefault(String amount);

  /// No description provided for @boqRunningBillHelp.
  ///
  /// In en, this message translates to:
  /// **'Bill measured work that isn\'t billed yet. The bill opens as an invoice draft for accounts to check and issue.'**
  String get boqRunningBillHelp;

  /// No description provided for @boqBillable.
  ///
  /// In en, this message translates to:
  /// **'{qty} {unit} billable'**
  String boqBillable(String qty, String unit);

  /// No description provided for @boqGstRate.
  ///
  /// In en, this message translates to:
  /// **'GST rate'**
  String get boqGstRate;

  /// No description provided for @boqCreateBill.
  ///
  /// In en, this message translates to:
  /// **'Create bill draft'**
  String get boqCreateBill;

  /// No description provided for @boqMbHistory.
  ///
  /// In en, this message translates to:
  /// **'Measurement Book · {item}'**
  String boqMbHistory(String item);

  /// No description provided for @boqMbNone.
  ///
  /// In en, this message translates to:
  /// **'Nothing measured yet.'**
  String get boqMbNone;

  /// No description provided for @boqImportHelp.
  ///
  /// In en, this message translates to:
  /// **'Pick the client\'s BOQ as an .xlsx file. Item, unit and quantity are needed; rate or amount is optional. Your column choices are remembered for the next file in this format.'**
  String get boqImportHelp;

  /// No description provided for @boqImportPick.
  ///
  /// In en, this message translates to:
  /// **'Pick a BOQ file'**
  String get boqImportPick;

  /// No description provided for @boqRowsReady.
  ///
  /// In en, this message translates to:
  /// **'{count} rows ready'**
  String boqRowsReady(int count);

  /// No description provided for @boqTargetNewPhase.
  ///
  /// In en, this message translates to:
  /// **'Into a new \"BOQ items\" phase'**
  String get boqTargetNewPhase;

  /// No description provided for @boqTargetPhase.
  ///
  /// In en, this message translates to:
  /// **'Into a phase'**
  String get boqTargetPhase;

  /// No description provided for @boqTargetActivity.
  ///
  /// In en, this message translates to:
  /// **'Under an activity, as sub-tasks'**
  String get boqTargetActivity;

  /// No description provided for @boqImportGo.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get boqImportGo;

  /// No description provided for @boqImportResult.
  ///
  /// In en, this message translates to:
  /// **'{added} added · {skipped} skipped · {mismatched} rate ≠ amount'**
  String boqImportResult(int added, int skipped, int mismatched);

  /// No description provided for @boqImportInvalid.
  ///
  /// In en, this message translates to:
  /// **'Row {n} skipped: item, unit and a quantity above 0 are needed'**
  String boqImportInvalid(int n);

  /// No description provided for @boqImportMismatch.
  ///
  /// In en, this message translates to:
  /// **'Row {n}: rate × quantity doesn\'t match the amount; the rate was kept'**
  String boqImportMismatch(int n);

  /// No description provided for @boqOpenTab.
  ///
  /// In en, this message translates to:
  /// **'Open the BOQ'**
  String get boqOpenTab;

  /// No description provided for @boqColItem.
  ///
  /// In en, this message translates to:
  /// **'Item'**
  String get boqColItem;

  /// No description provided for @boqColUnit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get boqColUnit;

  /// No description provided for @boqColQty.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get boqColQty;

  /// No description provided for @boqColCode.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get boqColCode;

  /// No description provided for @boqColCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get boqColCategory;

  /// No description provided for @boqColDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get boqColDescription;

  /// No description provided for @boqColRoom.
  ///
  /// In en, this message translates to:
  /// **'Room'**
  String get boqColRoom;

  /// No description provided for @boqColRate.
  ///
  /// In en, this message translates to:
  /// **'Rate'**
  String get boqColRate;

  /// No description provided for @boqColAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get boqColAmount;

  /// No description provided for @tallyTitle.
  ///
  /// In en, this message translates to:
  /// **'Tally export'**
  String get tallyTitle;

  /// No description provided for @tallyLedgers.
  ///
  /// In en, this message translates to:
  /// **'Ledger names'**
  String get tallyLedgers;

  /// No description provided for @tallySales.
  ///
  /// In en, this message translates to:
  /// **'Sales'**
  String get tallySales;

  /// No description provided for @tallyPurchase.
  ///
  /// In en, this message translates to:
  /// **'Purchase'**
  String get tallyPurchase;

  /// No description provided for @tallyPayment.
  ///
  /// In en, this message translates to:
  /// **'Payment'**
  String get tallyPayment;

  /// No description provided for @tallyReceipt.
  ///
  /// In en, this message translates to:
  /// **'Receipt'**
  String get tallyReceipt;

  /// No description provided for @tallyJournal.
  ///
  /// In en, this message translates to:
  /// **'Journal (wages)'**
  String get tallyJournal;

  /// No description provided for @tallyIncludeExported.
  ///
  /// In en, this message translates to:
  /// **'Include already exported'**
  String get tallyIncludeExported;

  /// No description provided for @tallyVoucherCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 voucher} other{{count} vouchers}}'**
  String tallyVoucherCount(int count);

  /// No description provided for @tallyTotal.
  ///
  /// In en, this message translates to:
  /// **'Total {amount}'**
  String tallyTotal(String amount);

  /// No description provided for @tallyUnmappedCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 ledger not mapped} other{{count} ledgers not mapped}}'**
  String tallyUnmappedCount(int count);

  /// No description provided for @tallyMapLedgers.
  ///
  /// In en, this message translates to:
  /// **'Map ledger names'**
  String get tallyMapLedgers;

  /// No description provided for @tallyExportXml.
  ///
  /// In en, this message translates to:
  /// **'Export Tally XML'**
  String get tallyExportXml;

  /// No description provided for @tallyDayBook.
  ///
  /// In en, this message translates to:
  /// **'Day book (Excel)'**
  String get tallyDayBook;

  /// No description provided for @tallyExported.
  ///
  /// In en, this message translates to:
  /// **'Exported: {logged} logged, {skipped} already exported'**
  String tallyExported(int logged, int skipped);

  /// No description provided for @tallyLog.
  ///
  /// In en, this message translates to:
  /// **'Export log'**
  String get tallyLog;

  /// No description provided for @tallyLogNone.
  ///
  /// In en, this message translates to:
  /// **'Nothing exported yet.'**
  String get tallyLogNone;

  /// No description provided for @tallyLogCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String tallyLogCount(int count);

  /// No description provided for @tallyLedgersHelp.
  ///
  /// In en, this message translates to:
  /// **'Type the ledger name as it is in your Tally. Leave it blank to use the name shown.'**
  String get tallyLedgersHelp;

  /// No description provided for @tallyLedgerSaved.
  ///
  /// In en, this message translates to:
  /// **'Ledger name saved'**
  String get tallyLedgerSaved;

  /// No description provided for @tallyKindVendors.
  ///
  /// In en, this message translates to:
  /// **'Vendors'**
  String get tallyKindVendors;

  /// No description provided for @tallyKindWorkers.
  ///
  /// In en, this message translates to:
  /// **'Workers'**
  String get tallyKindWorkers;

  /// No description provided for @tallyKindContractors.
  ///
  /// In en, this message translates to:
  /// **'Contractors'**
  String get tallyKindContractors;

  /// No description provided for @tallyKindClients.
  ///
  /// In en, this message translates to:
  /// **'Clients (projects)'**
  String get tallyKindClients;

  /// No description provided for @tallyKindCostHeads.
  ///
  /// In en, this message translates to:
  /// **'Cost heads'**
  String get tallyKindCostHeads;

  /// No description provided for @tallyKindFixed.
  ///
  /// In en, this message translates to:
  /// **'Bank, cash, GST and others'**
  String get tallyKindFixed;

  /// No description provided for @boqBillSentToAccounts.
  ///
  /// In en, this message translates to:
  /// **'Bill draft created and sent to accounts to check and issue.'**
  String get boqBillSentToAccounts;

  /// No description provided for @errorAiLimitReached.
  ///
  /// In en, this message translates to:
  /// **'Your firm has used this month\'s AI requests.'**
  String get errorAiLimitReached;

  /// No description provided for @errorAiFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get an AI draft. Try again, or fill it in yourself.'**
  String get errorAiFailed;

  /// No description provided for @aiSetupStart.
  ///
  /// In en, this message translates to:
  /// **'Plan with AI'**
  String get aiSetupStart;

  /// No description provided for @aiSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Plan a project with AI'**
  String get aiSetupTitle;

  /// No description provided for @aiBrief.
  ///
  /// In en, this message translates to:
  /// **'Brief'**
  String get aiBrief;

  /// No description provided for @aiBriefHint.
  ///
  /// In en, this message translates to:
  /// **'Rooms, scope, area, budget and dates, in a few lines'**
  String get aiBriefHint;

  /// No description provided for @aiPropose.
  ///
  /// In en, this message translates to:
  /// **'Propose a plan'**
  String get aiPropose;

  /// No description provided for @aiProposalTitle.
  ///
  /// In en, this message translates to:
  /// **'Proposed plan'**
  String get aiProposalTitle;

  /// No description provided for @aiProposalHelp.
  ///
  /// In en, this message translates to:
  /// **'Check the plan: untick optional work to skip it, change the days, remove added activities. Nothing is saved until you create the project.'**
  String get aiProposalHelp;

  /// No description provided for @aiDays.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get aiDays;

  /// No description provided for @aiAdded.
  ///
  /// In en, this message translates to:
  /// **'Added activities'**
  String get aiAdded;

  /// No description provided for @aiBudget.
  ///
  /// In en, this message translates to:
  /// **'Budget split'**
  String get aiBudget;

  /// No description provided for @aiCreateProject.
  ///
  /// In en, this message translates to:
  /// **'Create project'**
  String get aiCreateProject;

  /// No description provided for @ownerColAi.
  ///
  /// In en, this message translates to:
  /// **'AI'**
  String get ownerColAi;

  /// No description provided for @ownerAiShort.
  ///
  /// In en, this message translates to:
  /// **'AI {count}'**
  String ownerAiShort(int count);

  /// No description provided for @ownerAiLimits.
  ///
  /// In en, this message translates to:
  /// **'AI limits'**
  String get ownerAiLimits;

  /// No description provided for @ownerAiLimitsHelp.
  ///
  /// In en, this message translates to:
  /// **'AI requests a firm on each plan can make per month.'**
  String get ownerAiLimitsHelp;

  /// No description provided for @dprWorkDone.
  ///
  /// In en, this message translates to:
  /// **'Work done today'**
  String get dprWorkDone;

  /// No description provided for @aiDraft.
  ///
  /// In en, this message translates to:
  /// **'Draft with AI'**
  String get aiDraft;

  /// No description provided for @billAiRead.
  ///
  /// In en, this message translates to:
  /// **'Read bill photo'**
  String get billAiRead;

  /// No description provided for @billAiReadPdf.
  ///
  /// In en, this message translates to:
  /// **'Read bill PDF'**
  String get billAiReadPdf;

  /// No description provided for @billAiVendorHint.
  ///
  /// In en, this message translates to:
  /// **'On the bill: {name} ({gstin}). Pick the vendor, or add it first.'**
  String billAiVendorHint(String name, String gstin);

  /// No description provided for @requestAi.
  ///
  /// In en, this message translates to:
  /// **'From a note or photo'**
  String get requestAi;

  /// No description provided for @requestAiHint.
  ///
  /// In en, this message translates to:
  /// **'What\'s needed, e.g. 12 sheets 18mm ply, 50 m edge band. Tap the keyboard mic to speak.'**
  String get requestAiHint;

  /// No description provided for @requestAiPhotos.
  ///
  /// In en, this message translates to:
  /// **'Add photos'**
  String get requestAiPhotos;

  /// No description provided for @requestAiGo.
  ///
  /// In en, this message translates to:
  /// **'Draft lines'**
  String get requestAiGo;

  /// No description provided for @requestNotInCatalogue.
  ///
  /// In en, this message translates to:
  /// **'Not in catalogue: {name}'**
  String requestNotInCatalogue(String name);

  /// No description provided for @requestPickItem.
  ///
  /// In en, this message translates to:
  /// **'Pick item'**
  String get requestPickItem;

  /// No description provided for @requestPickSearch.
  ///
  /// In en, this message translates to:
  /// **'Search the catalogue'**
  String get requestPickSearch;

  /// No description provided for @askTitle.
  ///
  /// In en, this message translates to:
  /// **'Ask IPMAPP'**
  String get askTitle;

  /// No description provided for @askHelp.
  ///
  /// In en, this message translates to:
  /// **'Ask about your firm\'s projects, money and site work in plain English. Answers use only what you can see in the app.'**
  String get askHelp;

  /// No description provided for @askUsage.
  ///
  /// In en, this message translates to:
  /// **'{used} of {limit} AI requests used this month'**
  String askUsage(int used, int limit);

  /// No description provided for @askHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. What is pending payment for Sharma Residence?'**
  String get askHint;

  /// No description provided for @askSend.
  ///
  /// In en, this message translates to:
  /// **'Ask'**
  String get askSend;

  /// No description provided for @askFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t answer that. Try rephrasing.'**
  String get askFailed;

  /// No description provided for @homeAskTileBody.
  ///
  /// In en, this message translates to:
  /// **'Questions about your projects and money, in plain English'**
  String get homeAskTileBody;

  /// No description provided for @aiEditBrief.
  ///
  /// In en, this message translates to:
  /// **'Edit brief'**
  String get aiEditBrief;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
