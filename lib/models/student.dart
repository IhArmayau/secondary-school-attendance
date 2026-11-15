import 'dart:io';

enum IdCardStyle { vertical, horizontal }

class Teacher {
  String name;
  String username;
  String password;
  List<String> assignedClasses;
  List<String> assignedSubjects;
  bool isClassTeacher;

  Teacher({
    required this.name,
    required this.username,
    required this.password,
    required this.assignedClasses,
    required this.assignedSubjects,
    this.isClassTeacher = false,
  });

  // Safe from JSON - never crashes if field is missing
  factory Teacher.fromJson(Map<String, dynamic> m) {
    return Teacher(
      name: m['name']?.toString() ?? '',
      username: m['username']?.toString() ?? m['user']?.toString() ?? '',
      password: m['password']?.toString() ?? m['pass']?.toString() ?? '',
      assignedClasses: m['assignedClasses'] != null
          ? List<String>.from(m['assignedClasses'])
          : (m['classes'] != null ? List<String>.from(m['classes']) : <String>[]),
      assignedSubjects: m['assignedSubjects'] != null
          ? List<String>.from(m['assignedSubjects'])
          : (m['subjects'] != null ? List<String>.from(m['subjects']) : <String>[]),
      isClassTeacher: m['isClassTeacher'] ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'username': username,
        'password': password,
        'assignedClasses': assignedClasses,
        'assignedSubjects': assignedSubjects,
        'isClassTeacher': isClassTeacher,
      };
}

class Student {
  String name;
  String admissionNo;
  String studentClass;
  String gender;
  String parentPhone;
  String teacherNote;
  String teacherRemark;
  String? photoPath;
  String classTeacherComment;
  String principalComment;

  Student({
    required this.name,
    required this.admissionNo,
    required this.studentClass,
    this.gender = 'Male',
    this.parentPhone = '',
    this.teacherNote = '',
    this.teacherRemark = '',
    this.photoPath,
    this.classTeacherComment = '',
    this.principalComment = '',
  });

  // Safe from JSON - never crashes if field is missing
  factory Student.fromJson(Map<String, dynamic> m) {
    return Student(
      name: m['name']?.toString() ?? '',
      admissionNo: m['admissionNo']?.toString() ?? m['adm']?.toString() ?? '',
      studentClass: m['studentClass']?.toString() ?? m['cls']?.toString() ?? '',
      gender: m['gender']?.toString() ?? 'Male',
      parentPhone: m['parentPhone']?.toString() ?? m['phone']?.toString() ?? '',
      teacherNote: m['teacherNote']?.toString() ?? m['note']?.toString() ?? '',
      teacherRemark: m['teacherRemark']?.toString() ?? m['remark']?.toString() ?? '',
      photoPath: m['photoPath']?.toString() ?? m['photo']?.toString(),
      classTeacherComment: m['classTeacherComment']?.toString() ?? m['ctComment']?.toString() ?? '',
      principalComment: m['principalComment']?.toString() ?? m['prComment']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'admissionNo': admissionNo,
        'studentClass': studentClass,
        'gender': gender,
        'parentPhone': parentPhone,
        'teacherNote': teacherNote,
        'teacherRemark': teacherRemark,
        'photoPath': photoPath,
        'classTeacherComment': classTeacherComment,
        'principalComment': principalComment,
      };
}
